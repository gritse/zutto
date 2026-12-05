//
//  HostShellTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What a session starts its shell with when the window leaves it out: chosen on the
/// machine the session runs on, which each test here says what it is. Nothing is
/// started, and nothing is asked of the machine the tests run on.
struct HostShellTests {
    private static let account = HostShell.Account(name: "claude", home: "/home/claude", shell: "/bin/bash")

    /// A machine with these variables in the session's environment, on which these
    /// programs can be run.
    private func machine(
        _ environment: [String: String] = [:],
        account: HostShell.Account? = HostShellTests.account,
        programs: Set<String> = ["/bin/bash", "/usr/bin/fish", "/bin/sh"]
    ) -> HostShell.Machine {
        HostShell.Machine(environment: environment, account: account) { programs.contains($0) }
    }

    private func chosen(_ start: ShellStart = ShellStart(), on machine: HostShell.Machine) -> HostShell {
        HostShell(start, on: machine)
    }

    // MARK: The shell

    @Test func shellTheEnvironmentNamesComesFirst() {
        let shell = chosen(on: machine(["SHELL": "/usr/bin/fish"]))

        #expect(shell.executable == "/usr/bin/fish")
        #expect(shell.name == "-fish")
    }

    @Test(arguments: ["/usr/bin/gone", "fish", "", "bin/bash"])
    func shellTheEnvironmentNamesThatCannotBeRunGivesTheAccountsShell(named: String) {
        let shell = chosen(on: machine(["SHELL": named]))

        #expect(shell.executable == "/bin/bash")
        #expect(shell.name == "-bash")
    }

    @Test func withoutAShellInTheEnvironmentTheAccountsIsStarted() {
        #expect(chosen(on: machine()).executable == "/bin/bash")
    }

    @Test func accountsShellThatCannotBeRunGivesTheOneEverySystemHas() {
        let account = HostShell.Account(name: "claude", home: "/home/claude", shell: "/usr/sbin/nologin")
        let shell = chosen(on: machine(account: account))

        #expect(shell.executable == "/bin/sh")
        #expect(shell.name == "-sh")
    }

    /// A user that only a directory service knows has no entry the program can read.
    @Test func withoutAnAccountAndAShellTheOneEverySystemHasIsStarted() {
        let shell = chosen(on: machine(["HOME": "/home/ldap-user"], account: nil))

        #expect(shell.executable == "/bin/sh")
        #expect(shell.directory == "/home/ldap-user")
    }

    // MARK: The folder

    @Test func shellStartsInTheHomeFolderOfTheEnvironment() {
        #expect(chosen(on: machine(["HOME": "/srv/home/claude"])).directory == "/srv/home/claude")
    }

    @Test(arguments: [[:], ["HOME": ""], ["HOME": "relative"]])
    func withoutAHomeFolderInTheEnvironmentTheAccountsIsWhereTheShellStarts(environment: [String: String]) {
        #expect(chosen(on: machine(environment)).directory == "/home/claude")
    }

    @Test func withNoHomeFolderAnywhereTheShellStartsInTheRootFolder() {
        #expect(chosen(on: machine(account: nil)).directory == "/")
    }

    // MARK: The environment

    /// What is about the session and not the shell stays behind: what the program
    /// set on itself, what ssh said of a connection that is gone by the time a later
    /// window connects, and the notes of the shell that ran `start`.
    @Test func environmentIsTheSessionsOwnWithoutWhatIsAboutTheSession() {
        let shell = chosen(on: machine([
            "PATH": "/home/claude/.local/bin:/usr/bin:/bin",
            "LANG": "C.UTF-8",
            "HOME": "/home/claude",
            "USER": "claude",
            "LOGNAME": "claude",
            "SHELL": "/usr/bin/fish",
            "XDG_RUNTIME_DIR": "/run/user/1000",
            "LIBDISPATCH_LOG": "NO",
            "SSH_CLIENT": "192.0.2.4 51234 22",
            "SSH_CONNECTION": "192.0.2.4 51234 192.0.2.9 22",
            "SSH_AUTH_SOCK": "/tmp/ssh-XXXX/agent.1",
            "SSH_TTY": "/dev/pts/3",
            "PWD": "/home/claude/work",
            "OLDPWD": "/home/claude",
            "SHLVL": "1",
            "_": "/home/claude/.local/bin/hangar-session",
        ]))

        #expect(shell.environment == [
            "HOME=/home/claude",
            "LANG=C.UTF-8",
            "LOGNAME=claude",
            "PATH=/home/claude/.local/bin:/usr/bin:/bin",
            "SHELL=/usr/bin/fish",
            "USER=claude",
            "XDG_RUNTIME_DIR=/run/user/1000",
        ])
    }

    @Test func shellFindsItselfNamedWhateverTheEnvironmentSaid() {
        let shell = chosen(on: machine(["SHELL": "/usr/bin/gone"]))

        #expect(shell.environment.contains("SHELL=/bin/bash"))
        #expect(!shell.environment.contains("SHELL=/usr/bin/gone"))
    }

    @Test func accountFillsInWhoAndWhereWhenTheEnvironmentDoesNotSay() {
        let shell = chosen(on: machine(["USER": "", "PATH": "/usr/bin"]))

        #expect(shell.environment == ["HOME=/home/claude", "LOGNAME=claude", "PATH=/usr/bin", "SHELL=/bin/bash", "USER=claude"])
    }

    @Test func whatTheEnvironmentSaysOfWhoAndWhereIsKept() {
        let shell = chosen(on: machine(["HOME": "/srv/home/c", "USER": "c", "LOGNAME": "c"]))

        #expect(shell.environment == ["HOME=/srv/home/c", "LOGNAME=c", "SHELL=/bin/bash", "USER=c"])
    }

    /// Only the window knows what its terminal is to a program.
    @Test func whatTheWindowSaysOfItsTerminalIsSetOverTheEnvironment() {
        let start = ShellStart(terminalEnvironment: ["TERM=xterm-256color", "COLORTERM=truecolor", "TERM_PROGRAM=Hangar"])
        let shell = chosen(start, on: machine(["TERM": "dumb", "HOME": "/home/claude", "USER": "claude", "LOGNAME": "claude"]))

        #expect(shell.environment == [
            "COLORTERM=truecolor",
            "HOME=/home/claude",
            "LOGNAME=claude",
            "SHELL=/bin/bash",
            "TERM=xterm-256color",
            "TERM_PROGRAM=Hangar",
            "USER=claude",
        ])
    }

    @Test func entryOfTheTerminalWithoutANameIsLeftOut() {
        let start = ShellStart(terminalEnvironment: ["=x", "TERM", "TERM=xterm"])
        let shell = chosen(start, on: machine(["HOME": "/h", "USER": "u", "LOGNAME": "u"]))

        #expect(shell.environment == ["HOME=/h", "LOGNAME=u", "SHELL=/bin/bash", "TERM=xterm", "USER=u"])
    }

    // MARK: What the window said

    /// A window on the session's own machine says all of it, and all of it is taken
    /// as said: nothing of the machine is looked at.
    @Test func startThatSaysEverythingIsTakenAsItIs() {
        let shell = chosen(.sample, on: machine(["SHELL": "/usr/bin/fish", "HOME": "/home/claude", "SSH_TTY": "/dev/pts/3"]))

        #expect(shell == HostShell(.sample, on: machine(account: nil, programs: [])))
        #expect(shell.executable == "/bin/zsh")
        #expect(shell.environment == ["TERM=xterm-256color", "LANG=en_US.UTF-8"])
        #expect(shell.name == "-zsh")
        #expect(shell.directory == "/Users/me")
    }

    /// Each of the four is chosen by itself: a window can say only where the shell
    /// starts, and a folder that is said is not checked here.
    @Test func whatIsSaidIsKeptAndTheRestIsChosen() {
        let shell = chosen(ShellStart(directory: "/srv/www"), on: machine(["HOME": "/home/claude"]))

        #expect(shell.executable == "/bin/bash")
        #expect(shell.name == "-bash")
        #expect(shell.directory == "/srv/www")
        #expect(shell.environment.contains("SHELL=/bin/bash"))
    }

    @Test func shellThatIsSaidGetsTheNameOfALoginShellAndIsNotCheckedHere() {
        let shell = chosen(ShellStart(executable: "/opt/bin/elvish"), on: machine())

        #expect(shell.executable == "/opt/bin/elvish")
        #expect(shell.name == "-elvish")
        #expect(shell.environment.contains("SHELL=/opt/bin/elvish"))
    }

    @Test func terminalIsSetOverAnEnvironmentThatWasSaidWhichKeepsItsOrder() {
        let start = ShellStart(environment: ["TERM=dumb", "LANG=C", "A=1"], terminalEnvironment: ["TERM=xterm-256color"])

        #expect(chosen(start, on: machine()).environment == ["LANG=C", "A=1", "TERM=xterm-256color"])
    }

    // MARK: This machine

    /// The machine the tests run on has an account for whoever runs them, with a
    /// shell that can be run, and its own environment.
    @Test func thisMachineHasAnAccountAndAShellThatCanBeRun() throws {
        let machine = HostShell.Machine.thisOne
        let account = try #require(machine.account)

        #expect(!account.name.isEmpty)
        #expect(account.home.hasPrefix("/"))
        #expect(machine.canRun("/bin/sh"))
        #expect(!machine.canRun("/bin"))
        #expect(!machine.canRun("/nonexistent/shell"))
        #expect(HostShell(ShellStart()).executable.hasPrefix("/"))
    }
}

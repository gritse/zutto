//
//  ShellEnvironmentTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

struct ShellEnvironmentTests {
    private let account = UserAccount(name: "me", home: "/Users/me", shell: "/bin/zsh")

    /// The environment a shell gets from an app with `environment`, by name.
    private func variables(
        from environment: [String: String],
        shell: String = "/bin/zsh",
        tools: String? = nil,
        scripts: String? = nil
    ) -> [String: String] {
        let entries = ShellEnvironment.make(from: environment, shell: shell, version: "0.3", account: account, tools: tools, scripts: scripts)
        var variables: [String: String] = [:]

        for entry in entries {
            let parts = entry.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)

            variables[String(parts[0])] = String(parts[1])
        }

        return variables
    }

    @Test func shellIsTheOneThatIsStarted() {
        #expect(variables(from: [:], shell: "/opt/homebrew/bin/fish")["SHELL"] == "/opt/homebrew/bin/fish")
    }

    @Test func inheritedShellIsReplaced() {
        #expect(variables(from: ["SHELL": "/bin/sh"])["SHELL"] == "/bin/zsh")
    }

    @Test func terminalIsNamedAsZuttoWithItsVersion() {
        let variables = variables(from: [:])

        #expect(variables["TERM_PROGRAM"] == "Zutto")
        #expect(variables["TERM_PROGRAM_VERSION"] == "0.3")
        #expect(variables["TERM"] == "xterm-256color")
        #expect(variables["COLORTERM"] == "truecolor")
    }

    @Test func inheritedTerminalNameIsReplaced() {
        let variables = variables(from: ["TERM_PROGRAM": "ghostty", "TERM_PROGRAM_VERSION": "1.2", "TERM": "xterm-ghostty"])

        #expect(variables["TERM_PROGRAM"] == "Zutto")
        #expect(variables["TERM_PROGRAM_VERSION"] == "0.3")
        #expect(variables["TERM"] == "xterm-256color")
    }

    @Test func vteVersionIsRemoved() {
        #expect(variables(from: ["VTE_VERSION": "7003"])["VTE_VERSION"] == nil)
    }

    @Test func otherVariablesPassThrough() {
        let variables = variables(from: ["PATH": "/usr/bin:/bin", "SSH_AUTH_SOCK": "/tmp/agent", "LANG": "uk_UA.UTF-8"])

        #expect(variables["PATH"] == "/usr/bin:/bin")
        #expect(variables["SSH_AUTH_SOCK"] == "/tmp/agent")
        #expect(variables["LANG"] == "uk_UA.UTF-8")
    }

    @Test func missingAccountVariablesComeFromTheAccount() {
        let variables = variables(from: [:])

        #expect(variables["LOGNAME"] == "me")
        #expect(variables["USER"] == "me")
        #expect(variables["HOME"] == "/Users/me")
    }

    @Test func inheritedAccountVariablesAreKept() {
        let variables = variables(from: ["USER": "root", "HOME": "/var/root"])

        #expect(variables["USER"] == "root")
        #expect(variables["HOME"] == "/var/root")
        #expect(variables["LOGNAME"] == "me")
    }

    @Test func languageFallsBackToUTF8() {
        #expect(variables(from: [:])["LANG"] == "en_US.UTF-8")
    }

    @Test func whatTheStartingTerminalSaysAboutItselfIsRemoved() {
        let variables = variables(from: [
            "GHOSTTY_RESOURCES_DIR": "/Applications/Ghostty.app/Contents/Resources/ghostty",
            "ITERM_SESSION_ID": "w0t0p0",
            "TERM_SESSION_ID": "ABC",
            "PWD": "/tmp",
        ])

        #expect(variables["GHOSTTY_RESOURCES_DIR"] == nil)
        #expect(variables["ITERM_SESSION_ID"] == nil)
        #expect(variables["TERM_SESSION_ID"] == nil)
        #expect(variables["PWD"] == nil)
    }

    @Test func whatXcodeAddsToADebugRunIsRemoved() {
        let variables = variables(from: [
            "DYLD_FRAMEWORK_PATH": "/DerivedData/Products/Debug",
            "__XCODE_BUILT_PRODUCTS_DIR_PATHS": "/DerivedData/Products/Debug",
            "__XPC_DYLD_LIBRARY_PATH": "/DerivedData/Products/Debug",
            "OS_ACTIVITY_DT_MODE": "YES",
            "NSZombieEnabled": "YES",
        ])

        #expect(variables.keys.filter { $0.contains("DYLD") || $0.contains("XCODE") }.isEmpty)
        #expect(variables["OS_ACTIVITY_DT_MODE"] == nil)
        #expect(variables["NSZombieEnabled"] == nil)
    }

    @Test func entriesAreSortedByName() {
        let entries = ShellEnvironment.make(from: ["ZED": "1", "ALPHA": "2"], shell: "/bin/zsh", version: "0.3", account: account, tools: nil)

        #expect(entries == entries.sorted())
        #expect(entries.first == "ALPHA=2")
    }

    /// The shell of the old view reads the script that names its tab as a session's
    /// does: zsh is told the scripts' folder as its own, with the person's own kept to
    /// be put back, beside the tool's folder; a shell without a script, and one
    /// started without the folder, is started as it is.
    @Test func shellThatHasAScriptIsToldToReadIt() {
        let scripts = "/Users/me/Library/Application Support/Zutto/shell-integration/0123"
        let tools = "/Users/me/Library/Application Support/Zutto/bin"
        let own = ["PATH": "/usr/bin:/bin", "ZDOTDIR": "/Users/me/.config/zsh", "ZUTTO_ZSH_ZDOTDIR": "/stale"]
        let zsh = variables(from: own, tools: tools, scripts: scripts)

        #expect(zsh["ZDOTDIR"] == scripts + "/zsh")
        #expect(zsh["ZUTTO_ZSH_ZDOTDIR"] == "/Users/me/.config/zsh")
        #expect(zsh["ZUTTO_BIN_DIR"] == tools)

        let bash = variables(from: [:], shell: "/opt/homebrew/bin/bash", scripts: scripts)

        #expect(bash["ENV"] == scripts + "/bash/zutto.bash")
        #expect(bash["POSIXLY_CORRECT"] == "1")

        #expect(variables(from: own, shell: "/opt/homebrew/bin/fish", scripts: scripts) == variables(from: own, shell: "/opt/homebrew/bin/fish"))
        #expect(variables(from: own)["ZDOTDIR"] == "/Users/me/.config/zsh")
    }

    /// A shell on this Mac finds `zutto` last on its search path, and its folder by name.
    @Test func toolsFolderIsNamedAndLastOnThePath() {
        let tools = "/Users/me/Library/Application Support/Zutto/bin"
        let variables = variables(from: ["PATH": "/usr/bin:/bin"], tools: tools)

        #expect(variables["ZUTTO_BIN_DIR"] == tools)
        #expect(variables["PATH"] == "/usr/bin:/bin:" + tools)
        #expect(self.variables(from: ["PATH": "/bin:" + tools], tools: tools)["PATH"] == "/bin:" + tools)
    }

    @Test func noToolsFolderWithoutTheLink() {
        let variables = variables(from: ["PATH": "/usr/bin:/bin"])

        #expect(variables["ZUTTO_BIN_DIR"] == nil)
        #expect(variables["PATH"] == "/usr/bin:/bin")
    }
}

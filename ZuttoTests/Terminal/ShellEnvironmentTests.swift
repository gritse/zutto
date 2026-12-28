//
//  ShellEnvironmentTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    @Test func claudeCodeIsToldToShowImages() {
        #expect(variables(from: [:])["CLAUDE_CODE_FORCE_TERMINAL_IMAGES"] == "1")
    }

    /// A value of the person's own is not replaced, whatever it is.
    @Test(arguments: ["0", "", "1"])
    func inheritedChoiceOfImagesIsKept(value: String) {
        let name = "CLAUDE_CODE_FORCE_TERMINAL_IMAGES"

        #expect(variables(from: [name: value])[name] == value)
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

    /// Whether a shell the app starts reads the scripts is decided in one place, from
    /// the config, from who runs the tab's shell and from the folder: with the setting
    /// on, the scripts are written and their folder is handed on, and it is the one the
    /// shell is told to read.
    @Test func shellOfTheTabsOwnViewHasTheScriptsWrittenAndIsToldToReadThem() throws {
        let folder = try TemporaryFolder()
        let bash = "/opt/homebrew/bin/bash"

        let scripts = try #require(ShellEnvironment.scripts(for: bash, config: Config(), onRelay: false, under: folder.url.path))

        #expect(scripts.hasPrefix(folder.url.path + "/"))
        #expect(FileManager.default.fileExists(atPath: scripts + "/bash/zutto.bash"))
        #expect(FileManager.default.fileExists(atPath: scripts + "/zsh/.zshenv"))
        #expect(variables(from: [:], shell: bash, scripts: scripts)["ENV"] == scripts + "/bash/zutto.bash")

        // A program that has no script is started as it is, whatever the setting.
        #expect(ShellEnvironment.scripts(for: "/opt/homebrew/bin/fish", config: Config(), onRelay: false, under: folder.url.path) == nil)
    }

    /// `shell-integration = none` writes nothing and adds nothing: the folder stays as
    /// it was, and the shell's variables are those of a shell started without scripts.
    @Test func settingThatSaysNoneWritesNoScriptsAndAddsNothing() throws {
        let folder = try TemporaryFolder()
        let none = Config(values: ["shell-integration": ["none"]])
        let own = ["PATH": "/usr/bin:/bin", "ZDOTDIR": "/Users/me/.config/zsh"]

        for shell in ["/bin/zsh", "/opt/homebrew/bin/bash"] {
            let scripts = ShellEnvironment.scripts(for: shell, config: none, onRelay: false, under: folder.url.path)

            #expect(scripts == nil)
            #expect(variables(from: own, shell: shell, scripts: scripts) == variables(from: own, shell: shell))
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).isEmpty)
    }

    /// A tab on the relay gets nothing from the app: a session starts its shell, and
    /// the session's holder has the scripts from its agent. Nor does a shell started
    /// without a folder to write them to.
    @Test func tabOnTheRelayAndAShellWithoutAFolderGetNoScriptsFromTheApp() throws {
        let folder = try TemporaryFolder()
        let bash = "/opt/homebrew/bin/bash"

        #expect(ShellEnvironment.scripts(for: bash, config: Config(), onRelay: true, under: folder.url.path) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).isEmpty)
        #expect(ShellEnvironment.scripts(for: bash, config: Config(), onRelay: false, under: nil) == nil)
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

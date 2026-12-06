//
//  ShellEnvironmentTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

struct ShellEnvironmentTests {
    private let account = UserAccount(name: "me", home: "/Users/me", shell: "/bin/zsh")

    /// The environment a shell gets from an app with `environment`, by name.
    private func variables(from environment: [String: String], shell: String = "/bin/zsh") -> [String: String] {
        let entries = ShellEnvironment.make(from: environment, shell: shell, version: "0.3", account: account)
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

    @Test func terminalIsNamedAsHangarWithItsVersion() {
        let variables = variables(from: [:])

        #expect(variables["TERM_PROGRAM"] == "Hangar")
        #expect(variables["TERM_PROGRAM_VERSION"] == "0.3")
        #expect(variables["TERM"] == "xterm-256color")
        #expect(variables["COLORTERM"] == "truecolor")
    }

    @Test func inheritedTerminalNameIsReplaced() {
        let variables = variables(from: ["TERM_PROGRAM": "ghostty", "TERM_PROGRAM_VERSION": "1.2", "TERM": "xterm-ghostty"])

        #expect(variables["TERM_PROGRAM"] == "Hangar")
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
        let entries = ShellEnvironment.make(from: ["ZED": "1", "ALPHA": "2"], shell: "/bin/zsh", version: "0.3", account: account)

        #expect(entries == entries.sorted())
        #expect(entries.first == "ALPHA=2")
    }
}

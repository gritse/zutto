//
//  ShellEnvironment.swift
//  Hangar
//

import HangarRelay

/// The environment a tab's shell starts with: the app's own, as Terminal.app and Ghostty
/// pass theirs on, with what tells a program which shell and which terminal it runs in.
///
/// This is the one place that builds it, so that everything that starts a shell for
/// Hangar gives it the same environment.
nonisolated enum ShellEnvironment {
    /// The name programs find in `TERM_PROGRAM`.
    static let programName = "Hangar"

    /// The terminal type programs find in `TERM`, the one SwiftTerm answers to.
    static let terminalType = "xterm-256color"

    /// The language a shell gets when the app's environment names none, as SwiftTerm
    /// set it: without one, programs such as vi write text that is not UTF-8.
    static let fallbackLanguage = "en_US.UTF-8"

    /// Builds the shell's environment, as `NAME=value` entries sorted by name.
    ///
    /// - Parameters:
    ///   - environment: The app's own environment.
    ///   - shell: The shell that is started, which programs find in `SHELL`.
    ///   - version: The app's version, for `TERM_PROGRAM_VERSION`.
    ///   - account: The person's account, for `LOGNAME`, `USER` and `HOME` when the
    ///     app's environment lacks them.
    static func make(
        from environment: [String: String],
        shell: String,
        version: String,
        account: UserAccount
    ) -> [String] {
        var variables = environment.filter { !isLeftBehind($0.key) }

        variables["SHELL"] = shell
        variables.merge(terminalVariables(version: version)) { _, ofTheTerminal in ofTheTerminal }

        let fallbacks = [
            "LOGNAME": account.name,
            "USER": account.name,
            "HOME": account.home,
            "LANG": fallbackLanguage,
        ]

        for (name, value) in fallbacks where variables[name, default: ""].isEmpty {
            variables[name] = value
        }

        return variables.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
    }

    /// What tells a program which terminal it runs in, as `NAME=value` entries sorted
    /// by name. A shell on another machine gets these and nothing else from here:
    /// the rest of its environment is that machine's (`HostShell`).
    ///
    /// - Parameter version: The app's version, for `TERM_PROGRAM_VERSION`.
    static func ofTheTerminal(version: String) -> [String] {
        terminalVariables(version: version).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
    }

    private static func terminalVariables(version: String) -> [String: String] {
        [
            "TERM": terminalType,
            "COLORTERM": "truecolor",
            "TERM_PROGRAM": programName,
            "TERM_PROGRAM_VERSION": version,
        ]
    }

    /// What a program the app starts for a session is started with, its own program
    /// as a session's or one that carries the protocol: the app's environment
    /// without what is about the app's own run, such as the libraries Xcode injects
    /// for debugging. A session that is started this way keeps it for good. One the
    /// daemon starts has the daemon's, which is the system's. The shell's environment
    /// does not come from either: it travels in the protocol's `start`, made by `make`.
    static func ofASessionProgram(from environment: [String: String]) -> [String: String] {
        environment.filter { !isLeftBehind($0.key) }
    }

    /// Variables that are about something other than this shell, and must not reach it.
    ///
    /// - `VTE_VERSION` makes programs think they run in a VTE terminal. Ghostty removes
    ///   it too.
    /// - What the terminal Hangar was started from says about itself: its session, its
    ///   own settings. `TERM_PROGRAM` and its version are replaced, not removed.
    /// - What Xcode adds to a run for debugging. Libraries injected into the app would
    ///   be injected into every program the shell starts.
    /// - Where the shell that started Hangar was. The new shell starts somewhere else.
    ///
    /// A session process is started without them too (`SessionProcessLauncher`): what
    /// Xcode injects into the app must not be injected into it.
    static func isLeftBehind(_ name: String) -> Bool {
        removedNames.contains(name) || removedPrefixes.contains { name.hasPrefix($0) }
    }

    private static let removedNames: Set = [
        "VTE_VERSION",
        "TERM_SESSION_ID",
        "LC_TERMINAL",
        "LC_TERMINAL_VERSION",
        "WINDOWID",
        "OS_ACTIVITY_DT_MODE",
        "NSZombieEnabled",
        "NSUnbufferedIO",
        "PWD",
        "OLDPWD",
        "SHLVL",
    ]

    private static let removedPrefixes = [
        "GHOSTTY_",
        "ITERM_",
        "KITTY_",
        "WEZTERM_",
        "DYLD_",
        "__XCODE_",
        "__XPC_DYLD_",
    ]
}

//
//  ShellEnvironment.swift
//  Zutto
//

import ZuttoRelay

/// The environment a tab's shell starts with: the app's own, as Terminal.app and Ghostty
/// pass theirs on, with what tells a program which shell and which terminal it runs in.
///
/// This is the one place that builds it, so that everything that starts a shell for
/// Zutto gives it the same environment.
nonisolated enum ShellEnvironment {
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
    ///   - tools: The folder of the link to `zutto`, the app's tool, when the link is
    ///     there (`ToolLink`): named in `ZUTTO_BIN_DIR` and put last on `PATH`.
    ///   - scripts: The folder the scripts of the shell integration were written to
    ///     (`ShellIntegration.scripts(forShellAt:under:)`), or `nil` for a shell that is
    ///     started as it is. A shell that has a script is told to read it, last, so
    ///     that the script puts back what the shell would have had.
    static func make(
        from environment: [String: String],
        shell: String,
        version: String,
        account: UserAccount,
        tools: String?,
        scripts: String? = nil
    ) -> [String] {
        var variables = environment.filter { !isLeftBehind($0.key) }

        variables["SHELL"] = shell
        variables.merge(terminalVariables(version: version)) { _, ofTheTerminal in ofTheTerminal }
        variables.merge(TerminalVariables.unlessSet) { own, _ in own }

        let fallbacks = [
            "LOGNAME": account.name,
            "USER": account.name,
            "HOME": account.home,
            "LANG": fallbackLanguage,
        ]

        for (name, value) in fallbacks where variables[name, default: ""].isEmpty {
            variables[name] = value
        }

        if let tools {
            ToolFolder.add(tools, to: &variables)
        }

        if let scripts {
            ShellIntegration.add(scripts, forShellAt: shell, to: &variables)
        }

        return variables.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
    }

    /// The scripts of the shell integration for a shell the app is about to start,
    /// written under `folder`: what `make` is handed as `scripts`. `nil`, with nothing
    /// written, when the config says `shell-integration = none`, for a tab on the
    /// relay, whose shell a session starts and whose holder has its own, and without a
    /// folder; `nil` too for a program that has no script and when they could not be
    /// written (`ShellIntegration.scripts(forShellAt:under:)`). The shell is then
    /// started as it is.
    ///
    /// - Parameters:
    ///   - shell: The program that is about to be started.
    ///   - config: The settings the tab has.
    ///   - onRelay: Whether a session runs the tab's shell, and not the tab's own view.
    ///   - folder: Where the app keeps the scripts (`StorageLocations.shellScriptsFolder`).
    static func scripts(for shell: String, config: Config, onRelay: Bool, under folder: String?) -> String? {
        guard !onRelay, config.integratesShells, let folder else {
            return nil
        }

        return ShellIntegration.scripts(forShellAt: shell, under: folder)
    }

    private static func terminalVariables(version: String) -> [String: String] {
        TerminalVariables.entries(version: version)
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
    /// - What the terminal Zutto was started from says about itself: its session, its
    ///   own settings. `TERM_PROGRAM` and its version are replaced, not removed.
    /// - What Xcode adds to a run for debugging. Libraries injected into the app would
    ///   be injected into every program the shell starts.
    /// - Where the shell that started Zutto was. The new shell starts somewhere else.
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

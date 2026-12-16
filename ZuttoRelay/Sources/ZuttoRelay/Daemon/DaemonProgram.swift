//
//  DaemonProgram.swift
//  Zutto
//

/// Zutto Agent, the program that is the daemon and the sessions on a Mac: where it is
/// in an app bundle, and the words that start it in a mode. The app and the agent both
/// ask here.
///
/// ```
/// Zutto.app/Contents/Helpers/Zutto Agent.app/Contents/MacOS/Zutto Agent daemon
/// Zutto.app/Contents/Helpers/Zutto Agent.app/Contents/MacOS/Zutto Agent session serve <socket> --ready-fd N
/// ```
public nonisolated enum DaemonProgram {
    /// The word that asks for a session's program.
    public static let sessionWord = "session"

    /// The word that asks for the daemon.
    public static let daemonWord = "daemon"

    /// The word that asks for the agent's socket on the standard input and output
    /// (`AgentBridge`): how Zutto on another Mac speaks to this one's agent.
    public static let connectWord = "connect"

    /// The word that asks for a session's socket, named after it, on the standard
    /// input and output: how Zutto on another Mac shows a session of this one.
    public static let attachWord = "attach"

    /// The name of the link to the program of the copy that keeps the catalog
    /// (`StableLink`), which `connect` and `attach` are asked through.
    public static let linkName = "zutto-session"

    /// The option that names the socket a daemon listens on.
    public static let socketOption = "--socket"

    /// The option that names the folder of the catalog a daemon on a socket of its
    /// own keeps (`CatalogPlace`).
    public static let catalogOption = "--catalog"

    /// The option that has a daemon with a catalog of its own say another build
    /// number than its bundle's: for tests of the catalog's hand-over.
    public static let agentOption = "--agent"

    /// After `daemon --socket <path>`, for tests: the program the holders of its
    /// catalog start in place of the account's shell (`HolderShell.program`).
    public static let holderShellOption = "--holder-shell"

    /// The option of `daemon` that names the descriptor it says on whether it serves
    /// the catalog, for the `connect` that started it on Linux (`AgentReadiness`).
    public static let readyOption = SessionCommand.readyOption

    /// The word `zutto-session` prints its version for.
    public static let versionWord = "--version"

    /// What the program calls itself in what it prints as a session's program.
    public static let sessionName = "Zutto Agent session"

    /// Where Zutto Agent is inside Zutto.app, from the app's bundle.
    public static let bundleInApp = "Contents/Helpers/Zutto Agent.app"

    /// Where the program is inside Zutto Agent's bundle.
    public static let executableInBundle = "Contents/MacOS/Zutto Agent"

    /// The program of Zutto Agent's bundle at a path.
    public static func executable(inBundle bundle: String) -> String {
        bundle + "/" + executableInBundle
    }

    /// Zutto Agent's program at a path as a session's program, asked with
    /// `session` before the command.
    public static func session(executable: String) -> SessionProgram {
        SessionProgram(executable: executable, words: [sessionWord], name: sessionName)
    }

    /// The program of Zutto Agent's bundle that is inside the app at a path.
    public static func executable(inApp app: String) -> String {
        executable(inBundle: app + "/" + bundleInApp)
    }
}

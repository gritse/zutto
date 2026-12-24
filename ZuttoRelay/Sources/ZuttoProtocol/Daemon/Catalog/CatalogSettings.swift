//
//  CatalogSettings.swift
//  Zutto
//

/// What the Zutto on a Mac tells its agent of its settings, for what the agent does
/// with nobody asking: it brings lost sessions back at its start (0.6). The Zutto
/// on the Mac sends them (`settings`), at every connection and whenever they change;
/// the agent keeps them beside the catalog, so that they hold at the next login.
///
/// ```
/// {"resume_claude":false}
/// {"shell_integration":"none"}
/// {"restore_programs":["lazygit","btop"]}
/// {"colors":{"background":{"blue":12336,"green":8224,"red":4112},"foreground":…,"palette":[…]}}
/// ```
///
/// A setting that is left out is as it was, and one that was never told is on, but
/// for the programs that come back, of which there are none until a list is told. A
/// setting that is not known is skipped: an agent from before `colors`, from before
/// `shell_integration` or from before `restore_programs` takes the rest.
public nonisolated struct CatalogSettings: Codable, Equatable, Sendable {
    /// Whether a session's new shell is typed the line that brings its Claude Code
    /// session back (`tab-restore-claude-code-session`).
    public var resumeClaude: Bool?

    /// The colors a terminal of the Zutto that tells them is styled with now, in the
    /// appearance it shows, as its windows tell a session in `restyle`. The agent
    /// tells them each holder it watches, which takes them while no window is there
    /// (`WireFeature.watch`): a tab nobody shows answers a program that asks for its
    /// colors, or for light or dark, as a shown one would, and tells one that asked to
    /// be told when they change. They are not kept in the settings' file but in one of
    /// their own (`CatalogPlace.colors`), and the Zutto tells them again at every
    /// connection. A Zutto on another Mac tells only them, so that what it shows of
    /// that Mac's sessions follows its own colors too: whoever told last wins.
    public var colors: WindowColors?

    /// Whether a session's shell is started with the script that names its tab after
    /// the command that runs (`shell-integration`): `none` for no, and `detect`, or any
    /// word an agent does not know, for yes, where the shell is one that has a script.
    /// It is text for good, so that a later Zutto can say more than yes and no.
    public var shellIntegration: String?

    /// The programs that come back with their tabs (`tab-restore-programs`), by
    /// their names: a session that ran one has it typed into its new shell with the
    /// arguments it had. From 0.1.9. An empty list is none, and says so: it is not
    /// left out, as a list that is left out is as it was. It is a list of texts for
    /// good, and the agent keeps of it what `CatalogLimits.kept(programs:)` does.
    public var restorePrograms: [String]?

    public init(
        resumeClaude: Bool? = nil,
        colors: WindowColors? = nil,
        shellIntegration: String? = nil,
        restorePrograms: [String]? = nil
    ) {
        self.resumeClaude = resumeClaude
        self.colors = colors
        self.shellIntegration = shellIntegration
        self.restorePrograms = restorePrograms
    }

    /// Whether a new shell brings Claude Code back: on, unless it was told off.
    public var resumesClaude: Bool {
        resumeClaude ?? true
    }

    /// Whether a new shell is started with its script: on, unless it was told `none`.
    public var integratesShells: Bool {
        shellIntegration != Self.noShellIntegration
    }

    /// The programs that come back with their tabs: none, unless a list was told.
    public var restoredPrograms: [String] {
        restorePrograms ?? []
    }

    /// These settings, with what another told changed and the rest as it was.
    public func taking(_ told: CatalogSettings) -> CatalogSettings {
        CatalogSettings(
            resumeClaude: told.resumeClaude ?? resumeClaude,
            colors: told.colors ?? colors,
            shellIntegration: told.shellIntegration ?? shellIntegration,
            restorePrograms: told.restorePrograms ?? restorePrograms
        )
    }

    /// The name of `resumeClaude` in the file and in a request.
    public static let resumeClaudeKey = "resume_claude"

    /// The name of `shellIntegration` in the file and in a request.
    public static let shellIntegrationKey = "shell_integration"

    /// The name of `restorePrograms` in the file and in a request.
    public static let restoreProgramsKey = "restore_programs"

    /// The one word of `shellIntegration` that means no.
    public static let noShellIntegration = "none"

    private enum CodingKeys: String, CodingKey {
        case resumeClaude = "resume_claude"
        case colors
        case shellIntegration = "shell_integration"
        case restorePrograms = "restore_programs"
    }
}

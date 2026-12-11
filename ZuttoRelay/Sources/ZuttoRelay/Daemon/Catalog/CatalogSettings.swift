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
/// {"colors":{"background":{"blue":12336,"green":8224,"red":4112},"foreground":…,"palette":[…]}}
/// ```
///
/// A setting that is left out is as it was, and one that was never told is on. A
/// setting that is not known is skipped: an agent from before `colors` takes the rest.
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

    public init(resumeClaude: Bool? = nil, colors: WindowColors? = nil) {
        self.resumeClaude = resumeClaude
        self.colors = colors
    }

    /// Whether a new shell brings Claude Code back: on, unless it was told off.
    public var resumesClaude: Bool {
        resumeClaude ?? true
    }

    /// These settings, with what another told changed and the rest as it was.
    public func taking(_ told: CatalogSettings) -> CatalogSettings {
        CatalogSettings(resumeClaude: told.resumeClaude ?? resumeClaude, colors: told.colors ?? colors)
    }

    /// The name of `resumeClaude` in the file and in a request.
    public static let resumeClaudeKey = "resume_claude"

    private enum CodingKeys: String, CodingKey {
        case resumeClaude = "resume_claude"
        case colors
    }
}

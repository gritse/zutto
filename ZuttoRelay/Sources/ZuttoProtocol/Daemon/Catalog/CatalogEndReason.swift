//
//  CatalogEndReason.swift
//  Zutto
//

/// Why a session's holder ended, as a word kept with the ended session: what a later
/// agent or Zutto decides by, such as starting again by itself a session that was
/// lost. A word that is not known is kept as it is.
public nonisolated struct CatalogEndReason: RawRepresentable, Codable, Hashable, Sendable {
    public var rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The holder ended without its shell ending by itself first: killed, crashed,
    /// or ended with the Mac, so the session can be started again as it was.
    public static let lost = CatalogEndReason(rawValue: "lost")

    /// Its shell ended by itself, with an exit status, too soon after it started for
    /// the session to be closed: whatever made it end is to be seen.
    public static let exited = CatalogEndReason(rawValue: "exited")

    /// The agent ended it because it was asked to (`end`).
    public static let asked = CatalogEndReason(rawValue: "asked")

    /// From 0.1.4: the agent ended its holder to start it again at once under its own
    /// program, as a `restart` with `outdated` asks; `session_restarted` follows. An
    /// agent that finds it so at a real start starts it again as one `lost`.
    public static let renewing = CatalogEndReason(rawValue: "renewing")
}

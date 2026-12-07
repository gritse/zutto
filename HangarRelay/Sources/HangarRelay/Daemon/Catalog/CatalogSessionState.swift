//
//  CatalogSessionState.swift
//  Hangar
//

/// Whether a session's holder runs, as a word: `running` or `ended`. A word that is
/// not known is kept as it is, not refused, because a newer agent may have more.
public nonisolated struct CatalogSessionState: RawRepresentable, Codable, Hashable, Sendable {
    public var rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The holder runs, or is being started.
    public static let running = CatalogSessionState(rawValue: "running")

    /// The holder ended: the tab is kept with its arrangement, and `restart` gives
    /// it a new one.
    public static let ended = CatalogSessionState(rawValue: "ended")
}

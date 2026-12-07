//
//  CatalogProgramStatus.swift
//  Hangar
//

/// What a program in a session reported about itself (OSC 7501), as the agent heard
/// it from the session's holder: told in a `snapshot` and a `status` event, kept in
/// no catalog.
///
/// ```
/// {"app":"claude","id":"","state":"working"}
/// ```
///
/// `state` is a word, kept as it is: a newer program may report one that is not
/// known yet, and a Hangar skips what it does not know.
public nonisolated struct CatalogProgramStatus: Codable, Equatable, Sendable {
    /// Which of the program's records it is; empty for its only one.
    public var id: String

    /// `idle`, `working`, `done`, `blocked` or `error`.
    public var state: String

    /// The program that reported it, or `nil`.
    public var app: String?

    public init(id: String, state: String, app: String? = nil) {
        self.id = id
        self.state = state
        self.app = app
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case state
        case app
    }
}

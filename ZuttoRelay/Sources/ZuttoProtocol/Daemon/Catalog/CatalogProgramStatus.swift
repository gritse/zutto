//
//  CatalogProgramStatus.swift
//  Zutto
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
/// known yet, and a Zutto skips what it does not know.
///
/// ```
/// {"app":"claude","entered":{"done":1798113600000,"idle":1798113900000,"working":1798113000000},"id":"","state":"idle"}
/// ```
///
/// `entered` (0.1.9) says when each state of the record last began, by the states'
/// names, in whole milliseconds since 1970 by the wall clock of the machine the
/// session runs on: only the states the record has been in, and left out when no time
/// is known, as for a session whose holder is from before it until its program's
/// state changes. The agent says these facts and decides nothing by them but which phone
/// that asked is told what (`push_subscribe`, 0.1.12): what is sorted or shown by them is
/// for whoever reads them to choose. It is an object of whole numbers for good.
public nonisolated struct CatalogProgramStatus: Codable, Equatable, Sendable {
    /// Which of the program's records it is; empty for its only one.
    public var id: String

    /// `idle`, `working`, `done`, `blocked` or `error`.
    public var state: String

    /// The program that reported it, or `nil`.
    public var app: String?

    /// When each state last began, by its name, or `nil` when no time is known.
    public var entered: [String: Int]?

    public init(id: String, state: String, app: String? = nil, entered: [String: Int]? = nil) {
        self.id = id
        self.state = state
        self.app = app
        self.entered = entered
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case state
        case app
        case entered
    }
}

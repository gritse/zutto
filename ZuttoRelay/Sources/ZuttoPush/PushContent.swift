//
//  PushContent.swift
//  Zutto
//

import Foundation

/// What a message to a phone says, before it is sealed (`PushSeal`): a JSON object.
///
/// ```
/// {"app":"claude-code","at":1798570000000,"began":1798569990000,"catalog":"6B1F…","id":"…",
///  "in":"api","kind":"blocked","session":"8F3A…","tab":"fix login","v":1,"waiting":2,"workspace":"0C1D…"}
/// ```
///
/// The names and types of the fields are for good, as an agent is updated late. A new field
/// comes without a new `v`, and one that is not known is skipped; `v` rises only when an
/// older phone would misread the rest, and a phone that does not know it does not read on.
/// The name of the machine is not in it: a phone knows the machine by the key that opened
/// the message.
public nonisolated struct PushContent: Codable, Equatable, Sendable {
    /// The number of this content.
    static let version = 1

    /// The most bytes the agent puts into `tab` and into `workspaceName`, so that a
    /// content fits a message with every other field at its longest.
    public static let textBytes = 120

    /// The message's name (`PushSecret.messageID`): the same at each try.
    public var id: String

    /// When the agent made the message, in milliseconds since 1970.
    public var at: Int

    /// What it tells.
    public var kind: PushKind

    /// The session, the workspace it is in and the catalog they are of, by their ids.
    public var session: String?
    public var workspace: String?
    public var catalog: String?

    /// The program, as it calls itself.
    public var app: String?

    /// What the tab is called.
    public var tab: String?

    /// What its workspace is called (`in`).
    public var workspaceName: String?

    /// When the state began, in milliseconds since 1970, by the machine's clock.
    public var began: Int?

    /// How many tabs of the machine wait for the person as the message is made: Apple
    /// keeps one message alone for a phone that is not reached.
    public var waiting: Int?

    public init(
        id: String,
        at: Int,
        kind: PushKind,
        session: String? = nil,
        workspace: String? = nil,
        catalog: String? = nil,
        app: String? = nil,
        tab: String? = nil,
        workspaceName: String? = nil,
        began: Int? = nil,
        waiting: Int? = nil
    ) {
        self.id = id
        self.at = at
        self.kind = kind
        self.session = session
        self.workspace = workspace
        self.catalog = catalog
        self.app = app
        self.tab = tab
        self.workspaceName = workspaceName
        self.began = began
        self.waiting = waiting
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case at
        case kind
        case session
        case workspace
        case catalog
        case app
        case tab
        case workspaceName = "in"
        case began
        case waiting
    }

    private enum VersionKey: String, CodingKey {
        case version = "v"
    }

    public init(from decoder: any Decoder) throws {
        let version = try decoder.container(keyedBy: VersionKey.self).decode(Int.self, forKey: .version)

        guard version == Self.version else {
            throw PushSealError.unreadable
        }

        let fields = try decoder.container(keyedBy: CodingKeys.self)

        id = try fields.decode(String.self, forKey: .id)
        at = try fields.decode(Int.self, forKey: .at)
        kind = try fields.decode(PushKind.self, forKey: .kind)
        session = try fields.decodeIfPresent(String.self, forKey: .session)
        workspace = try fields.decodeIfPresent(String.self, forKey: .workspace)
        catalog = try fields.decodeIfPresent(String.self, forKey: .catalog)
        app = try fields.decodeIfPresent(String.self, forKey: .app)
        tab = try fields.decodeIfPresent(String.self, forKey: .tab)
        workspaceName = try fields.decodeIfPresent(String.self, forKey: .workspaceName)
        began = try fields.decodeIfPresent(Int.self, forKey: .began)
        waiting = try fields.decodeIfPresent(Int.self, forKey: .waiting)
    }

    public func encode(to encoder: any Encoder) throws {
        var version = encoder.container(keyedBy: VersionKey.self)
        var fields = encoder.container(keyedBy: CodingKeys.self)

        try version.encode(Self.version, forKey: .version)
        try fields.encode(id, forKey: .id)
        try fields.encode(at, forKey: .at)
        try fields.encode(kind, forKey: .kind)
        try fields.encodeIfPresent(session, forKey: .session)
        try fields.encodeIfPresent(workspace, forKey: .workspace)
        try fields.encodeIfPresent(catalog, forKey: .catalog)
        try fields.encodeIfPresent(app, forKey: .app)
        try fields.encodeIfPresent(tab, forKey: .tab)
        try fields.encodeIfPresent(workspaceName, forKey: .workspaceName)
        try fields.encodeIfPresent(began, forKey: .began)
        try fields.encodeIfPresent(waiting, forKey: .waiting)
    }
}

public nonisolated extension PushContent {
    /// The message, sealed for a phone.
    func sealed(for recipient: PushRecipient) throws -> Data {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        return try PushSeal.seal(encoder.encode(self), for: recipient)
    }

    /// The message in a body, opened with the phone's keys.
    ///
    /// - Throws: A `PushSealError`: whatever it is, the phone shows what it shows of a
    ///   message it cannot read.
    init(opening body: Data, with keys: PushKeys) throws {
        let content = try PushSeal.open(body, with: keys)

        do {
            self = try JSONDecoder().decode(PushContent.self, from: content)
        } catch {
            throw PushSealError.unreadable
        }
    }
}

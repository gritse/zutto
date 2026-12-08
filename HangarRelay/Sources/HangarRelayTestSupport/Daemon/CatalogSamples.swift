//
//  CatalogSamples.swift
//  HangarTests
//

@testable import HangarRelay

/// A catalog, a workspace and a session with their lines, which the tests of the
/// catalog share, those of its values and those of its file. `Daemon/` here is left
/// out of the Linux build, as the library's is.
enum CatalogSamples {
    static let catalogID = "6B1F2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D"
    static let workspaceID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5"
    static let sessionID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081"
    static let claudeID = "5D6E7F80-1A2B-4C3D-8E4F-5A6B7C8D9E0F"

    /// Where the tests' sessions have their sockets.
    static let socketFolder = "/var/folders/xy/T/hangar"

    static let workspace = CatalogWorkspace(id: workspaceID, number: 3, name: "Work", icon: "hammer", color: "blue")

    static let workspaceLine = #"{"color":"blue","icon":"hammer","id":"\#(workspaceID)","name":"Work","number":3}"#

    static let session = CatalogSession(
        id: sessionID,
        socket: socketFolder + "/" + sessionID,
        workspace: workspaceID,
        name: "build",
        directory: "/Users/me/work",
        claude: CatalogClaude(id: claudeID)
    )

    static let sessionLine = #"{"claude":{"id":"\#(claudeID)"},"directory":"/Users/me/work","id":"\#(sessionID)","name":"build","#
        + #""socket":"\#(socketFolder)/\#(sessionID)","state":"running","workspace":"\#(workspaceID)"}"#

    /// A catalog of the workspace and the session, at a revision.
    static func catalog(revision: Int) -> Catalog {
        Catalog(id: catalogID, revision: revision, workspaces: [workspace], sessions: [session])
    }

    /// A message as its line, without the newline.
    static func line<Message: Encodable>(_ message: Message) -> String {
        String(decoding: DaemonLine.encoded(message).dropLast(), as: UTF8.self)
    }

    /// A line read as a message.
    static func read<Message: Decodable>(_ type: Message.Type, _ line: String) -> Message? {
        DaemonLine.decoded(type, from: Array(line.utf8))
    }
}

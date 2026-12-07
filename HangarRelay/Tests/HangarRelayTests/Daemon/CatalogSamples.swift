//
//  CatalogSamples.swift
//  HangarRelayTests
//

@testable import HangarRelay

/// A workspace, a session and their lines, which the tests of the catalog share. They
/// are here, beside the tests of `Daemon/`, and not in `HangarRelayTestSupport`,
/// because `Daemon/` is not in the Linux build.
enum CatalogSamples {
    static let workspaceID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5"
    static let otherWorkspaceID = "1A2B3C4D-5E6F-4A7B-8C9D-0E1F2A3B4C5D"
    static let sessionID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081"
    static let otherSessionID = "9E8D7C6B-5A49-4382-9170-6F5E4D3C2B1A"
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

    /// A message as its line, without the newline.
    static func line<Message: Encodable>(_ message: Message) -> String {
        String(decoding: DaemonLine.encoded(message).dropLast(), as: UTF8.self)
    }

    /// A line read as a message.
    static func read<Message: Decodable>(_ type: Message.Type, _ line: String) -> Message? {
        DaemonLine.decoded(type, from: Array(line.utf8))
    }
}

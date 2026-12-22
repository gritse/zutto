//
//  CatalogSamples.swift
//  ZuttoTests
//

@testable import ZuttoRelay

/// A catalog, a workspace and a session with their lines, which the tests of the
/// catalog share, those of its values and those of its file. `Daemon/` here is left
/// out of the Linux build, as the library's is.
enum CatalogSamples {
    static let catalogID = "6B1F2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D"
    static let workspaceID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5"
    static let sessionID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7081"
    static let claudeID = "5D6E7F80-1A2B-4C3D-8E4F-5A6B7C8D9E0F"

    /// Where the tests' sessions have their sockets.
    static let socketFolder = "/var/folders/xy/T/zutto"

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

    static let splitID = "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F"
    static let paneID = "9A1B2C3D-4E5F-4A6B-8C7D-8E9F0A1B2C3D"

    /// A split of the session and another, side by side, the session on the left
    /// with a third of the room.
    static let split = CatalogSplit(
        id: splitID,
        layout: .split(axis: .horizontal, ratio: 0.333, first: .pane(session: sessionID), second: .pane(session: paneID))
    )

    static let layoutLine = #"{"axis":"horizontal","first":{"session":"\#(sessionID)"},"ratio":0.333,"second":{"session":"\#(paneID)"}}"#

    static let splitLine = #"{"id":"\#(splitID)","layout":\#(layoutLine)}"#

    static let folderID = "7E0F1A2B-3C4D-4E5F-8A6B-7C8D9E0F1A2B"

    /// A folder (0.1.6).
    static let folder = CatalogFolder(id: folderID, name: "Infra")

    static let folderLine = #"{"id":"\#(folderID)","name":"Infra"}"#

    static let innerFolderID = "8A1B2C3D-4E5F-4A6B-9C7D-8E9F0A1B2C3D"

    /// A folder in that one.
    static let innerFolder = CatalogFolder(id: innerFolderID, name: "DNS", folder: folderID)

    static let innerFolderLine = #"{"folder":"\#(folderID)","id":"\#(innerFolderID)","name":"DNS"}"#

    /// The workspace in the folder.
    static var workspaceInFolder: CatalogWorkspace {
        var workspace = workspace

        workspace.folder = folderID

        return workspace
    }

    static let workspaceInFolderLine = #"{"color":"blue","folder":"\#(folderID)","icon":"hammer","id":"\#(workspaceID)","name":"Work","number":3}"#

    /// A catalog of the workspace and the session, at a revision.
    static func catalog(revision: Int) -> Catalog {
        Catalog(id: catalogID, revision: revision, workspaces: [workspace], sessions: [session])
    }

    /// That catalog with the two folders: the workspace is in the outer one, after the
    /// inner one.
    static func catalogWithFolders(revision: Int) -> Catalog {
        Catalog(
            id: catalogID,
            revision: revision,
            workspaces: [workspaceInFolder],
            sessions: [session],
            folders: [folder, innerFolder],
            order: [folderID, innerFolderID, workspaceID]
        )
    }

    static let orderLine = #"["\#(folderID)","\#(innerFolderID)","\#(workspaceID)"]"#

    /// A message as its line, without the newline.
    static func line<Message: Encodable>(_ message: Message) -> String {
        String(decoding: DaemonLine.encoded(message).dropLast(), as: UTF8.self)
    }

    /// A line read as a message.
    static func read<Message: Decodable>(_ type: Message.Type, _ line: String) -> Message? {
        DaemonLine.decoded(type, from: Array(line.utf8))
    }
}

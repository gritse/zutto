//
//  MessageAttachment.swift
//  ZuttoEngine
//

public import Foundation
internal import ZuttoClient

/// A file that goes with a message (`TabTerminal.send(_:with:)`): a picture for the program to look at, or any
/// other file for it to open.
public nonisolated struct MessageAttachment: Identifiable, Hashable, Sendable {
    public let id: UUID

    /// Where it is on this phone, for as long as it is being sent. It is sent as it is.
    public let file: URL

    /// What it is called. Its extension says what it is: a picture is what `isPicture` says, and anything else is
    /// a file.
    public let name: String

    public init(id: UUID = UUID(), file: URL, name: String) {
        self.id = id
        self.file = file
        self.name = name
    }

    /// Whether it is one of the pictures a program takes from a path that is pasted: PNG, JPEG, GIF or WebP. Any
    /// other picture, as a HEIC, goes as a file.
    public var isPicture: Bool {
        FileStaging.imageExtensions.contains(fileExtension)
    }

    var fileExtension: String {
        URL(filePath: name).pathExtension.lowercased()
    }

    /// The most one may have, as in the Mac app.
    public static let byteLimit = 16 * 1024 * 1024

    /// The most one message takes, as in the Mac app.
    public static let countLimit = 10
}

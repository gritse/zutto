//
//  PastedImage.swift
//  Hangar
//

import Foundation

/// An image a paste in a tab on another machine sends there, in place of pasting it:
/// a file of this Mac's, or the picture itself, as PNG, when the pasteboard has no
/// file of it (a screenshot copied to the clipboard).
nonisolated enum PastedImage: Equatable, Sendable {
    /// An image file, by its absolute path on this Mac.
    case file(path: String)

    /// The picture, as PNG.
    case data(Data)

    /// The kinds of file sent as an image, by their extension in lowercase: those
    /// Claude Code attaches from a pasted path. Any other file is pasted as its
    /// path on this Mac, as before.
    static let fileExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp"]

    /// The most an image may be, as herdr has it: a larger one is not sent.
    static let byteLimit = 16 * 1024 * 1024

    /// Whether a file of this path is sent as an image.
    static func isImageFile(_ path: String) -> Bool {
        fileExtensions.contains(URL(fileURLWithPath: path).pathExtension.lowercased())
    }

    /// The extension the copy on the machine gets: the file's, in lowercase, or
    /// `png` for the picture itself.
    var fileExtension: String {
        switch self {
        case .file(let path): URL(fileURLWithPath: path).pathExtension.lowercased()
        case .data: "png"
        }
    }
}

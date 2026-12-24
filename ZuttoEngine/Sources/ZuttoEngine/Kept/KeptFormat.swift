//
//  KeptFormat.swift
//  ZuttoEngine
//

internal import Foundation

/// How something that is kept is written and read: one JSON object on one line, its
/// keys in order, with the number of its format. What says a higher number than this
/// app knows was written by a newer one, and is not read. A file of a newer app is
/// never written over. Its key reads as one this phone cannot use, stays in the
/// keychain, and is replaced only when the person asks for another key.
nonisolated enum KeptFormat {
    /// The format this app writes, of every file and keychain item alike.
    static let current = 1

    /// The bytes that are kept for a value.
    static func bytes(of value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        return try encoder.encode(value) + Data("\n".utf8)
    }

    /// Reads what was kept: the number first, so that what a newer app wrote is told
    /// from what is broken.
    static func reading<Contents: Decodable & Equatable & Sendable>(_ data: Data, as contents: Contents.Type) -> Kept<Contents> {
        let decoder = JSONDecoder()

        guard let format = try? decoder.decode(Numbered.self, from: data).format, format >= 1 else {
            return .unreadable(isFromANewerApp: false)
        }

        guard format <= current else {
            return .unreadable(isFromANewerApp: true)
        }

        guard let contents = try? decoder.decode(Contents.self, from: data) else {
            return .unreadable(isFromANewerApp: false)
        }

        return .found(contents)
    }

    private struct Numbered: Decodable {
        let format: Int
    }
}

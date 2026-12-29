//
//  PushSecret.swift
//  Zutto
//

import Foundation

/// The secret a phone shares with one machine, 32 random bytes: the pre-shared key of
/// every message to it (`PushSeal`), and what the names in them are made from
/// (`PushSecret+Names.swift`).
///
/// There is none of another length: the libraries that seal and open would take one of 16
/// bytes, or of none, without a word, and the RFC wants 32 at least.
///
/// Printed or written to a log, it says nothing of itself.
public nonisolated struct PushSecret: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// How many bytes it has.
    public static let size = 32

    /// The secret itself, for whoever keeps it or hands it on.
    public let bytes: Data

    /// The secret in these bytes, or `nil` when they are not 32.
    public init?(_ bytes: Data) {
        guard bytes.count == Self.size else {
            return nil
        }

        self.bytes = Data(bytes)
    }

    /// The secret in this text, base64url without padding, or `nil` when it is none.
    public init?(text: String) {
        guard let bytes = Data(base64URL: text) else {
            return nil
        }

        self.init(bytes)
    }

    /// A new one, from the system's random bytes.
    public static func random() -> PushSecret {
        PushSecret(SymmetricKey(size: .bits256))
    }

    private init(_ key: SymmetricKey) {
        bytes = key.withUnsafeBytes { Data($0) }
    }

    /// As text, base64url without padding, as a phone hands it to an agent.
    public var text: String {
        bytes.base64URL
    }

    var key: SymmetricKey {
        SymmetricKey(data: bytes)
    }

    public var description: String {
        "PushSecret"
    }

    public var debugDescription: String {
        description
    }

    public var customMirror: Mirror {
        Mirror(self, children: [])
    }
}

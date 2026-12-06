//
//  ProgramBuild.swift
//  Hangar
//

import Foundation
import Security

/// Which build of Hangar Agent a bundle is: the hash of its code signature (its
/// cdhash), as hexadecimal text.
///
/// ```
/// bc945e6c102b83b836e3e92d5a008b9c773810b5
/// ```
///
/// The signature covers the program, the `Info.plist` and every other file of the
/// bundle, so a build whose agent changed in anything has another, and two builds of
/// Hangar with the same agent have the same: an update of Hangar that left the agent
/// as it was keeps its copy and its daemon. A copy of the bundle keeps the signature,
/// and so its build. Ad hoc and team signatures both have one.
///
/// It names the copy's folder, its launch agent and its daemon's socket, and the
/// daemon says it in its `hello`.
public nonisolated struct ProgramBuild: Hashable, Sendable {
    /// The hash as text: lowercase hexadecimal digits.
    public let text: String

    /// A build that says this of itself, as a daemon's `hello` carries it.
    public init(text: String) {
        self.text = text
    }

    /// Reads which build the bundle at a path is, from its signature.
    ///
    /// - Returns: `nil` when nothing is at the path, or it has no signature.
    public init?(bundle path: String) {
        var code: SecStaticCode?

        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else {
            return nil
        }

        var information: CFDictionary?

        guard SecCodeCopySigningInformation(code, [], &information) == errSecSuccess,
              let read = information as? [String: Any],
              let hash = read[kSecCodeInfoUnique as String] as? Data,
              !hash.isEmpty
        else {
            return nil
        }

        text = hash.map { String(format: "%02x", $0) }.joined()
    }

    /// Whether a text can be a build: what a folder of copies may be named. Forty
    /// hexadecimal digits for a hash of 20 bytes, and up to 64 for a longer one.
    public static func isBuild(_ text: String) -> Bool {
        let digits = text.utf8

        return (40...64).contains(digits.count) && digits.allSatisfy { byte in
            (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains(byte)
        }
    }
}

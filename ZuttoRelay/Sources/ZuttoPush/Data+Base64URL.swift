//
//  Data+Base64URL.swift
//  Zutto
//

import Foundation

public nonisolated extension Data {
    /// The bytes as base64url without padding (RFC 4648, section 5), as every key, secret
    /// and name of a message is written.
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// The bytes in such a text, or `nil` when it is none: with padding, with a
    /// character of the other base64, or of a length no bytes have.
    init?(base64URL text: String) {
        guard !text.contains(where: { "+/=".contains($0) }) else {
            return nil
        }

        let base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")

        self.init(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4))
    }
}

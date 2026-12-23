//
//  ProgramBuild+Bundle.swift
//  Zutto
//

import Foundation
import Security

// Which build a bundle on this Mac is, read from its code signature.

public nonisolated extension ProgramBuild {
    /// Reads which build the bundle at a path is, from its signature.
    ///
    /// - Returns: `nil` when nothing is at the path, or it has no signature.
    init?(bundle path: String) {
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

        self.init(text: hash.map { String(format: "%02x", $0) }.joined())
    }
}

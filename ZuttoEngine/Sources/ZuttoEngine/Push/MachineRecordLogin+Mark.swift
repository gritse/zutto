//
//  MachineRecordLogin+Mark.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import ZuttoPush

nonisolated extension MachineRecord.Login {
    /// What a machine's keys remember of how it was reached as they were made
    /// (`PushShared.Machine.reached`): the same for two logins that are the same, and no
    /// other. It is a hash, as the extension that opens messages reads those keys and has no
    /// use for a host or a user, and one with the keys' own id in it, so that it says
    /// nothing beside another machine's either.
    ///
    ///     base64url(SHA-256(["<phone>","<host>","<port>","<user>"] as JSON))
    func mark(for phone: UUID) -> String {
        // Two texts that are equal to Swift can differ in their bytes.
        let parts = [phone.uuidString, place.host, String(place.port), user].map(\.precomposedStringWithCanonicalMapping)
        let encoder = JSONEncoder()

        encoder.outputFormatting = .withoutEscapingSlashes

        // Texts alone, which there is always JSON for.
        return Data(SHA256.hash(data: (try? encoder.encode(parts)) ?? Data())).base64URL
    }
}

//
//  WireHello.swift
//  Hangar
//

/// What each side of the session protocol says of itself in its first frame, before
/// anything else and without waiting for the other's.
///
/// A session will outlive an update of the app (issue 57), so an app meets sessions of
/// another version, and the two have to find out what both speak.
nonisolated struct WireHello: Codable, Equatable, Sendable {
    /// The newest version of the protocol this side speaks.
    var version: Int

    /// The oldest version it still speaks.
    var minVersion: Int

    /// What it can do beyond its version, by name. A feature is used only when both
    /// sides name it, and nothing fails over one that only one side has. A `hello`
    /// that lists none need not say so.
    var features: [String]

    /// The terminal emulator it reads the output with (`EmulatorIdentity`). What is
    /// only comparable between equal emulators, as a paint's fingerprint, is compared
    /// only when both say the same. Empty for a peer that does not say: it is then
    /// equal to no emulator.
    var emulator: String

    private enum CodingKeys: String, CodingKey {
        case version
        case minVersion = "min_version"
        case features, emulator
    }

    init(version: Int, minVersion: Int, features: [String], emulator: String) {
        self.version = version
        self.minVersion = minVersion
        self.features = features
        self.emulator = emulator
    }

    /// Only the two versions have to be there: they are what the two sides agree by.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        version = try container.decode(Int.self, forKey: .version)
        minVersion = try container.decode(Int.self, forKey: .minVersion)
        features = try container.decodeIfPresent([String].self, forKey: .features) ?? []
        emulator = try container.decodeIfPresent(String.self, forKey: .emulator) ?? ""
    }

    /// What this build says of itself.
    static let current = WireHello(version: 1, minVersion: 1, features: [], emulator: EmulatorIdentity.current)

    /// The version to speak with a peer: the newest that both have.
    ///
    /// - Returns: `nil` when there is none, because one side's newest is older than
    ///   the other's oldest.
    func agreedVersion(with peer: WireHello) -> Int? {
        let agreed = min(version, peer.version)

        guard agreed >= max(minVersion, peer.minVersion) else {
            return nil
        }

        return agreed
    }
}

//
//  CatalogVersion.swift
//  Zutto
//

/// Which versions of the catalog's protocol one end speaks: the newest, and the
/// oldest it still speaks. Each end says its own in `hello`, and the two speak the
/// lower newest one, if that is one both still speak.
///
/// ```
/// {"min_version":4,"version":4}
/// ```
///
/// Version 2 (0.1.4) brought splits (`CatalogSplit`). Version 4 (0.1.6) brought folders
/// (`CatalogFolder`) and the one order of workspaces and folders, among which an `index`
/// counts, and is the least this build speaks: a Zutto or an agent before it is refused,
/// and refuses this one. Version 3 was in no release: it had folders, each kind counted
/// by itself.
public nonisolated struct CatalogVersion: Codable, Equatable, Sendable {
    public var version: Int

    public var minVersion: Int

    public init(version: Int, minVersion: Int) {
        self.version = version
        self.minVersion = minVersion
    }

    /// What this build speaks.
    public static let current = CatalogVersion(version: 4, minVersion: 4)

    /// What an agent says to the one that keeps the catalog, to have it handed over
    /// (`CatalogRequest.handoverHello`): version 1, for good, so that every agent
    /// that knows `retire` answers it, whatever the two speak otherwise. An agent
    /// that has no version in common with it, as from version 2 on, answers it all
    /// the same, and takes nothing but `retire` and `ping` on that connection.
    public static let handover = CatalogVersion(version: 1, minVersion: 1)

    /// The version this end and another speak, or `nil` when they have none in
    /// common.
    public func spoken(with other: CatalogVersion) -> Int? {
        let version = min(version, other.version)

        return version >= max(minVersion, other.minVersion) ? version : nil
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case minVersion = "min_version"
    }
}

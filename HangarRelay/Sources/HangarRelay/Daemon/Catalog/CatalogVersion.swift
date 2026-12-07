//
//  CatalogVersion.swift
//  Hangar
//

/// Which versions of the catalog's protocol one end speaks: the newest, and the
/// oldest it still speaks. Each end says its own in `hello`, and the two speak the
/// lower newest one, if that is one both still speak.
///
/// ```
/// {"min_version":1,"version":1}
/// ```
public nonisolated struct CatalogVersion: Codable, Equatable, Sendable {
    public var version: Int

    public var minVersion: Int

    public init(version: Int, minVersion: Int) {
        self.version = version
        self.minVersion = minVersion
    }

    /// What this build speaks.
    public static let current = CatalogVersion(version: 1, minVersion: 1)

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

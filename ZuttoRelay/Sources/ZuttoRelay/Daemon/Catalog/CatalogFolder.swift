//
//  CatalogFolder.swift
//  Zutto
//

/// A folder of workspaces, as the catalog has it (version 3, 0.1.6): its id and its
/// name. Which workspaces are in it each workspace says (`CatalogWorkspace.folder`),
/// as a session says its workspace, so that a workspace is in one folder at most and
/// a folder never names a workspace that is gone. A folder with no workspace stays.
///
/// ```
/// {"id":"7E0F1A2B-…","name":"Infra"}
/// ```
///
/// What is true of every folder of a catalog, which applying a request keeps so
/// (`Catalog+ApplyingFolders.swift`, `Catalog+Folders.swift`): its id is a UUID that
/// no other folder has, its name is not empty and has at most
/// `CatalogLimits.textBytes`, a catalog has at most `CatalogLimits.folders`, and
/// every workspace's folder is one the catalog has.
public nonisolated struct CatalogFolder: Codable, Equatable, Sendable {
    /// A UUID as uppercase text, which the Zutto that made it chose.
    public var id: String

    /// The name the person gave it, never empty.
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
    }
}

//
//  CatalogFolder.swift
//  Zutto
//

/// A folder of workspaces and of other folders, as the catalog has it (0.1.6): its id,
/// its name and the folder it is in itself. What is in it says so
/// (`CatalogWorkspace.folder`, `folder`), as a session says its workspace, so that
/// nothing is in two folders and a folder never names what is gone. An empty folder
/// stays.
///
/// ```
/// {"id":"7E0F1A2B-…","name":"Infra"}
/// {"folder":"7E0F1A2B-…","id":"8A1B2C3D-…","name":"DNS"}
/// ```
///
/// What is true of every folder of a catalog, which applying a request keeps so
/// (`Catalog+ApplyingFolders.swift`, `Catalog+Folders.swift`): its id is a UUID that
/// no other folder and no workspace has, its name is not empty and has at most
/// `CatalogLimits.textBytes`, a catalog has at most `CatalogLimits.folders`, the folder
/// it or a workspace is in is one the catalog has, and none is inside itself. How deep
/// they go is not limited here.
public nonisolated struct CatalogFolder: Codable, Equatable, Sendable {
    /// A UUID as uppercase text, which the Zutto that made it chose.
    public var id: String

    /// The name the person gave it, never empty.
    public var name: String

    /// The folder it is in, by that one's id, or `nil` at the top level.
    public var folder: String?

    public init(id: String, name: String, folder: String? = nil) {
        self.id = id
        self.name = name
        self.folder = folder
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case folder
    }
}

//
//  CatalogItem.swift
//  Zutto
//

/// One item of a catalog's arrangement: a workspace, or a folder. A catalog has them in
/// one list (`Catalog.items`), and an item's place is its place among its siblings,
/// those with the same parent, workspaces and folders in any mixed order, wherever the
/// others are in the list.
public nonisolated enum CatalogItem: Equatable, Sendable, Identifiable {
    case workspace(CatalogWorkspace)
    case folder(CatalogFolder)

    public var id: String {
        switch self {
        case .workspace(let workspace): workspace.id
        case .folder(let folder): folder.id
        }
    }

    /// The id of the folder it is in, or `nil` at the top level.
    public var parent: String? {
        get {
            switch self {
            case .workspace(let workspace): workspace.folder
            case .folder(let folder): folder.folder
            }
        }
        set {
            switch self {
            case .workspace(var workspace):
                workspace.folder = newValue
                self = .workspace(workspace)

            case .folder(var folder):
                folder.folder = newValue
                self = .folder(folder)
            }
        }
    }

    /// The workspace, or `nil` for a folder.
    public var workspace: CatalogWorkspace? {
        if case .workspace(let workspace) = self { workspace } else { nil }
    }

    /// The folder, or `nil` for a workspace.
    public var folder: CatalogFolder? {
        if case .folder(let folder) = self { folder } else { nil }
    }
}

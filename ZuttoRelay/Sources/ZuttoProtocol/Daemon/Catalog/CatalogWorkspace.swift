//
//  CatalogWorkspace.swift
//  Zutto
//

/// A workspace as the catalog has it. Where it is in the sidebar is where it is among the
/// catalog's workspaces and folders of the same folder, or of none (`Catalog.items`).
///
/// ```
/// {"color":"blue","icon":"hammer","id":"0C1D2E3F-…","name":"Work","number":1}
/// {"folder":"7E0F1A2B-…","id":"0D2E3F40-…","number":4}
/// ```
public nonisolated struct CatalogWorkspace: Codable, Equatable, Sendable {
    /// A UUID as text, which the Zutto that made it chose.
    public var id: String

    /// The N in its title while it has no name, "Workspace N".
    public var number: Int

    /// The name the person gave it, or `nil`.
    public var name: String?

    /// The symbol the person gave it, or `nil` for the default. The agent keeps
    /// whatever it is told: a Zutto that does not know a symbol shows its default.
    public var icon: String?

    /// The colour the person gave its icon, or `nil` for the sidebar's.
    public var color: String?

    /// The folder it is in (0.1.6), by the folder's id, or `nil` at the top level.
    /// Always one the catalog has (`CatalogFolder`).
    public var folder: String?

    public init(id: String, number: Int, name: String? = nil, icon: String? = nil, color: String? = nil, folder: String? = nil) {
        self.id = id
        self.number = number
        self.name = name
        self.icon = icon
        self.color = color
        self.folder = folder
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case number
        case name
        case icon
        case color
        case folder
    }
}

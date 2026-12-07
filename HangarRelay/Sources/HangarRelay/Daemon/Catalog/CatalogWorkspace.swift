//
//  CatalogWorkspace.swift
//  Hangar
//

/// A workspace as the catalog has it. Where it is in the sidebar is where it is
/// among the catalog's workspaces.
///
/// ```
/// {"color":"blue","icon":"hammer","id":"0C1D2E3F-…","name":"Work","number":1}
/// ```
public nonisolated struct CatalogWorkspace: Codable, Equatable, Sendable {
    /// A UUID as text, which the Hangar that made it chose.
    public var id: String

    /// The N in its title while it has no name, "Workspace N".
    public var number: Int

    /// The name the person gave it, or `nil`.
    public var name: String?

    /// The symbol the person gave it, or `nil` for the default. The agent keeps
    /// whatever it is told: a Hangar that does not know a symbol shows its default.
    public var icon: String?

    /// The colour the person gave its icon, or `nil` for the sidebar's.
    public var color: String?

    public init(id: String, number: Int, name: String? = nil, icon: String? = nil, color: String? = nil) {
        self.id = id
        self.number = number
        self.name = name
        self.icon = icon
        self.color = color
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case number
        case name
        case icon
        case color
    }
}

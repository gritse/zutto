//
//  CatalogFileContents.swift
//  Hangar Agent
//

import HangarRelay

/// What the catalog's file holds: the catalog, and the number of the format it is
/// written in, side by side in one object.
///
/// ```
/// {"format":1,"id":"6B1F…","revision":12,"sessions":[…],"workspaces":[…]}
/// ```
///
/// The catalog is read only when the format is this agent's: one of another format
/// is read as an empty catalog, and the file then refuses it (`CatalogFile`).
nonisolated struct CatalogFileContents: Codable {
    var format: Int

    var catalog: Catalog

    init(format: Int, catalog: Catalog) {
        self.format = format
        self.catalog = catalog
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        format = try container.decode(Int.self, forKey: .format)
        catalog = format == CatalogFile.format ? try Catalog(from: decoder) : Catalog(id: "")
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(format, forKey: .format)
        try catalog.encode(to: encoder)
    }

    private enum CodingKeys: String, CodingKey {
        case format
    }
}

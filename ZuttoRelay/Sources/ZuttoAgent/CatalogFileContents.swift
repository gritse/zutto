//
//  CatalogFileContents.swift
//  Zutto Agent
//

import ZuttoRelay

/// What the catalog's file holds: the catalog, and the number of the format it is
/// written in, side by side in one object.
///
/// ```
/// {"folders":[…],"format":3,"id":"6B1F…","order":[…],"revision":12,"sessions":[…],"splits":[…],"workspaces":[…]}
/// ```
///
/// The catalog is read only when the format is one this agent reads: one of another
/// format is read as an empty catalog, and the file then refuses it (`CatalogFile`).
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
        catalog = CatalogFile.formatsRead.contains(format) ? try Catalog(from: decoder) : Catalog(id: "")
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

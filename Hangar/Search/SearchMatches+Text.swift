//
//  SearchMatches+Text.swift
//  Hangar
//

import Foundation

nonisolated extension SearchMatches {
    /// What the find bar says beside its field: "2 of 14", or "Not found".
    var summary: String {
        guard total > 0 else {
            return String(localized: "Not found")
        }

        guard index > 0 else {
            return String(localized: "\(total) found")
        }

        return String(localized: "\(index) of \(total)")
    }
}

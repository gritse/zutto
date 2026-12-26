//
//  EntryRow.swift
//  SidebarOutlineTests
//

import SidebarOutline
import SwiftUI

/// The row of an item of the tests: its id beside an icon, and its badge.
struct EntryRow: View {
    let entry: Entry

    var body: some View {
        Label(entry.id, systemImage: "terminal")
            .outlineBadge(entry.badge.map { Text($0) })
    }
}

#Preview {
    EntryRow(entry: Entry(id: "a"))
        .padding()
}

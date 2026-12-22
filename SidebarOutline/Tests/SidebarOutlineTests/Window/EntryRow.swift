//
//  EntryRow.swift
//  SidebarOutlineTests
//

import SwiftUI

/// The row of an item of the tests: its id beside an icon.
struct EntryRow: View {
    let entry: Entry

    var body: some View {
        Label(entry.id, systemImage: "terminal")
    }
}

#Preview {
    EntryRow(entry: Entry(id: "a"))
        .padding()
}

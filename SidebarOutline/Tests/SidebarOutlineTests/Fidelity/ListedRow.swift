//
//  ListedRow.swift
//  SidebarOutlineTests
//

import SwiftUI

/// The row of an item as Zutto's rows are laid out: a header is a text with room around
/// it, a folder's icon is a folder.
struct ListedRow: View {
    let entry: Entry

    var body: some View {
        if entry.id.count > 2 {
            Text(entry.id)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
        } else {
            Label(entry.id, systemImage: entry.id.first?.isUppercase == true ? "folder" : "terminal")
        }
    }
}

#Preview {
    VStack {
        ListedRow(entry: Entry(id: "This Mac"))
        ListedRow(entry: Entry(id: "A"))
        ListedRow(entry: Entry(id: "w1"))
    }
    .padding()
}

//
//  RecentDirectoryItems.swift
//  Zutto
//

import SwiftUI

/// The items of a menu that starts a workspace in a recent directory, each with its
/// whole path as its help tag.
struct RecentDirectoryItems: View {
    let items: [RecentDirectoryItem]

    /// Called with the directory the person chose.
    let open: (RecentDirectory) -> Void

    var body: some View {
        ForEach(items) { item in
            Button {
                open(item.directory)
            } label: {
                Label(item.title, systemImage: "folder")
            }
            .disabled(!item.isEnabled)
            .help(item.directory.path)
        }
    }
}

#Preview {
    Menu("Recent Directories") {
        RecentDirectoryItems(items: .samples) { _ in }
    }
    .padding()
}

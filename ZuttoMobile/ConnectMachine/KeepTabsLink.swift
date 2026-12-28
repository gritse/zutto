//
//  KeepTabsLink.swift
//  Zutto
//

import SwiftUI

/// Leads to what the person can do on a machine that ends their tabs at logout.
struct KeepTabsLink: View {
    /// How high it is at least, for a finger: a row of a form is high enough by itself.
    var minHeight: CGFloat?

    var body: some View {
        if let url = AboutLink.keepingTabs.url {
            Link(destination: url) {
                Text(AboutLink.keepingTabs.title)
                    .frame(minHeight: minHeight)
                    .contentShape(.rect)
            }
        }
    }
}

#Preview {
    KeepTabsLink()
}

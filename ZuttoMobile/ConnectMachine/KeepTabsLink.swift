//
//  KeepTabsLink.swift
//  Zutto
//

import SwiftUI

/// Leads to what the person can do on a machine that ends their programs at logout.
struct KeepTabsLink: View {
    /// The sign that stands before the text in a row of a form, and the room between them.
    static let sign = Image(systemName: "exclamationmark.triangle")
    static let spacing: CGFloat = 12

    /// Whether it is the row below that text, and begins where the text does.
    var standsUnderText = false

    /// How high it is at least, for a finger: a row of a form is high enough by itself.
    var minHeight: CGFloat?

    var body: some View {
        if let url = AboutLink.keepingTabs.url {
            Link(destination: url) {
                HStack(alignment: .firstTextBaseline, spacing: Self.spacing) {
                    if standsUnderText {
                        Self.sign
                            .hidden()
                    }

                    Text(AboutLink.keepingTabs.title)
                }
                .frame(minHeight: minHeight)
                .contentShape(.rect)
            }
        }
    }
}

#Preview {
    KeepTabsLink()
}

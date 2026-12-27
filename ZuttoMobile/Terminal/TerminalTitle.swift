//
//  TerminalTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The title of a tab's terminal, on glass of its own that takes the room the bar's buttons
/// leave: the tab's icon and its name.
struct TerminalTitle: View {
    @Environment(ZuttoStore.self) private var store

    let tab: WorkspaceTab

    var body: some View {
        HStack(spacing: 6) {
            ListRowIconView(icon: ListRowIcon(of: tab, in: store.workspace(tab.workspace)))

            Text(verbatim: tab.label)
                .font(.headline)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .glassEffect(in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TerminalTitle(tab: store.tabsWithNews[0])
        .padding()
        .environment(store)
}

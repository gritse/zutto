//
//  TerminalTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The title of a tab's terminal, on glass of its own that takes the room the bar's buttons
/// leave: the tab's icon and its name. Under a swipe it goes with the terminal, and the
/// title of the tab that comes follows it.
struct TerminalTitle: View {
    @Environment(ZuttoStore.self) private var store

    let pager: TabPager

    @State private var width: CGFloat = 0

    var body: some View {
        ZStack {
            if let tab = store.tab(pager.tabs.shown) {
                label(of: tab)
                    .offset(x: pager.progress * width)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
            }

            neighbour
                .offset(x: (pager.progress + (pager.offset < 0 ? 1 : -1)) * width)
                .accessibilityHidden(true)
        }
        // The bar is drawn apart from the screen, whose animations do not reach it.
        .animation(pager.animation, value: pager.progress)
        .frame(maxWidth: .infinity)
        .clipShape(.capsule)
        .glassEffect(in: .capsule)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    @ViewBuilder private var neighbour: some View {
        switch pager.neighbour {
        case .tab(let id):
            if let tab = store.tab(id) {
                label(of: tab)
            }

        case .new:
            TitleLabel(icon: .symbol("plus", .secondary), name: Text("New Tab"))

        case nil:
            EmptyView()
        }
    }

    private func label(of tab: WorkspaceTab) -> TitleLabel {
        TitleLabel(icon: ListRowIcon(of: tab, in: store.workspace(tab.workspace)), name: Text(verbatim: tab.label))
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TerminalTitle(pager: TabPager(store.tabsWithNews[0].id))
        .padding()
        .environment(store)
}

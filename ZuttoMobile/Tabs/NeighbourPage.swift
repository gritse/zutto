//
//  NeighbourPage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// What comes beside the terminal while the title is swiped: the look of another tab, or a
/// plus for one that is made when the finger lifts, in the accent colour once it would be.
struct NeighbourPage: View {
    @Environment(ZuttoStore.self) private var store

    let pager: TabPager
    let pictures: TerminalPictures

    var body: some View {
        ZStack {
            switch pager.neighbour {
            case .tab(let id):
                if let tab = store.tab(id) {
                    TabLook(tab: tab, picture: pictures[id])
                        .task(id: id) {
                            await pictures.load(id)
                        }
                }

            case .new:
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(pager.isMakingTab ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .scaleEffect(pager.isMakingTab ? 1.15 : 1)
                    .animation(.snappy(duration: 0.2), value: pager.isMakingTab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

            case nil:
                EmptyView()
            }
        }
        .offset(x: pager.offset < 0 ? pager.offset + pager.width + TabPager.gap : pager.offset - pager.width - TabPager.gap)
        .accessibilityHidden(true)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    NeighbourPage(pager: TabPager(store.tabsWithNews[0].id), pictures: TerminalPictures())
        .environment(store)
}

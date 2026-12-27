//
//  NeighbourPage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// What comes beside the terminal while the title is swiped: the look of another tab, with
/// what will be said over it, as that another Zutto shows it, or a plus for one that is made when the finger lifts, in the accent colour once it would be.
struct NeighbourPage: View {
    @Environment(ZuttoStore.self) private var store

    let pager: TabPager
    let pictures: TerminalPictures

    var body: some View {
        ZStack {
            switch pager.neighbour {
            case .tab(let id):
                if let tab = store.tab(id) {
                    let terminal = store.terminal(for: id)
                    let notice = notice(over: terminal)

                    TabLook(tab: tab, picture: pictures[id])
                        .opacity(notice == nil ? 1 : 0.3)
                        .overlay {
                            if let notice {
                                TerminalNoticeView(notice: notice, terminal: terminal)
                            }
                        }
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
        .offset(x: pager.offset + pager.distance(ofWidth: pager.width))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A tab that is not open is one that waits to be: that alone is not said.
    private func notice(over terminal: TabTerminal) -> TerminalNotice? {
        if case .opening = terminal.cover {
            return nil
        }

        return TerminalNotice(terminal.cover)
    }
}

#Preview {
    let store = ZuttoStore.preview()

    NeighbourPage(pager: TabPager(store.tabsWithNews[0].id), pictures: TerminalPictures())
        .environment(store)
}

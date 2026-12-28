//
//  TabsOverview.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// The tabs of a workspace as cards, as Safari shows its own: one is opened by a tap and
/// closed with its ✕, and at the bottom a new one is made, or the tab before is gone back
/// to.
struct TabsOverview: View {
    let tabs: [WorkspaceTab]

    /// The tab the cards begin at.
    let current: WorkspaceTab.ID

    let pictures: TerminalPictures
    let background: Color
    let canMakeTabs: Bool

    let open: (WorkspaceTab.ID) -> Void
    let makeTab: () -> Void
    let finish: () -> Void
    let cameIntoSight: (WorkspaceTab.ID) -> Void
    let tabsChanged: (_ old: [WorkspaceTab.ID], _ new: [WorkspaceTab.ID]) -> Void

    /// The width of a terminal's page by its height, without the keyboard.
    @State private var shape: CGFloat = 0.55

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 24) {
                    ForEach(tabs) { tab in
                        TabCard(
                            tab: tab,
                            picture: pictures[tab.id],
                            background: background,
                            shape: shape,
                            open: { open(tab.id) },
                            cameIntoSight: { cameIntoSight(tab.id) }
                        )
                        .task {
                            await pictures.load(tab.id)
                        }
                    }
                }
                .padding()
            }
            .onAppear {
                scroll.scrollTo(current, anchor: .center)
            }
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            if size.height > 0 {
                shape = size.width / size.height
            }
        }
        .safeAreaBar(edge: .bottom) {
            HStack(spacing: 16) {
                Button { makeTab() } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.medium))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("New Tab"))
                .disabled(!canMakeTabs)

                if !WindowCorner.isTaken {
                    Spacer()
                }

                FinishModeButton { finish() }

                if WindowCorner.isTaken {
                    Spacer()
                }
            }
            .padding(.horizontal, 24)
        }
        .background(Color(.systemGroupedBackground), ignoresSafeAreaEdges: .all)
        .ignoresSafeArea(.keyboard)
        .onChange(of: tabs.map(\.id)) { old, new in
            tabsChanged(old, new)
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()
    let tabs = store.machines[0].workspaces?.first?.tabs ?? []

    TabsOverview(
        tabs: tabs,
        current: tabs[0].id,
        pictures: TerminalPictures(),
        background: TerminalStyle.standard.dark.background,
        canMakeTabs: true,
        open: { _ in },
        makeTab: {},
        finish: {},
        cameIntoSight: { _ in },
        tabsChanged: { _, _ in }
    )
    .environment(store)
    .environment(CardFrames())
}

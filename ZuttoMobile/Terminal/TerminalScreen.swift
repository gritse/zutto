//
//  TerminalScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// One tab's terminal. What keeps it from being used, as another Zutto that shows it,
/// is said over its last picture. The terminal's background goes on under the bar and down
/// to the screen's edges.
struct TerminalScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let id: WorkspaceTab.ID
    let openTab: (WorkspaceTab.ID) -> Void

    private let style = TerminalStyle.standard

    var body: some View {
        let terminal = store.terminal(for: id)

        TerminalSurface(terminal, style: style)
            .opacity(terminal.cover == nil ? 1 : 0.3)
            .overlay {
                if let notice = TerminalNotice(terminal.cover) {
                    TerminalNoticeView(notice: notice, terminal: terminal)
                }
            }
            .background {
                (colorScheme == .dark ? style.dark : style.light).background
                    .ignoresSafeArea()
            }
            .navigationTitle(store.tab(id)?.label ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let tab = store.tab(id) {
                    ToolbarItem(placement: .principal) {
                        TerminalTitle(tab: tab)
                    }

                    ToolbarItem(placement: .primaryAction) {
                        TabMenu(tab: tab, openTab: openTab)
                    }
                }
            }
            .onChange(of: terminal.cover, initial: true) {
                // The tab was closed, here or on another Zutto.
                if terminal.cover == .gone {
                    dismiss()
                }
            }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    NavigationStack {
        TerminalScreen(id: store.tabsWithNews[0].id) { _ in }
    }
    .environment(store)
}

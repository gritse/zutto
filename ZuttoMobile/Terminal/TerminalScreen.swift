//
//  TerminalScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// One tab's terminal. What keeps it from being used, as another Zutto that shows it,
/// is said over its last picture.
struct TerminalScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let id: WorkspaceTab.ID

    var body: some View {
        let terminal = store.terminal(for: id)

        TerminalSurface(terminal)
            .opacity(terminal.cover == nil ? 1 : 0.3)
            .overlay {
                if let notice = TerminalNotice(terminal.cover) {
                    TerminalNoticeView(notice: notice, terminal: terminal)
                }
            }
            .navigationTitle(store.tab(id)?.label ?? "")
            .navigationBarTitleDisplayMode(.inline)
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
        TerminalScreen(id: store.tabsWithNews[0].id)
    }
    .environment(store)
}

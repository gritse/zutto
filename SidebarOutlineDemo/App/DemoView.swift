//
//  DemoView.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The demo's window: a sidebar, today's or the outline in the same place, and beside it
/// what was done in it.
struct DemoView: View {
    @Bindable var store: DemoStore

    var body: some View {
        NavigationSplitView {
            Group {
                if store.showsOutline {
                    OutlineSidebar(store: store)
                } else {
                    TodaySidebar(store: store)
                }
            }
            .safeAreaBar(edge: .bottom) {
                if store.hasBottomBar {
                    DemoBottomBar(store: store)
                }
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 210, max: 320)
        } detail: {
            DemoDetail(store: store)
        }
    }
}

#Preview {
    DemoView(store: DemoStore(content: .mixed, showsOutline: true))
        .frame(width: 800, height: 600)
}

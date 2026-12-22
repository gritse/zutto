//
//  TodaySidebar.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// Zutto's sidebar as it has been, a SwiftUI `List`, with the demo's rows: what the
/// outline is compared to. It has no drag.
struct TodaySidebar: View {
    @Bindable var store: DemoStore

    var body: some View {
        List(selection: $store.selection) {
            if store.isPlain {
                TodayRows(nodes: store.groups[0].children, store: store)
            } else {
                ForEach(store.groups) { group in
                    Section(isExpanded: $store[isExpanded: group.id]) {
                        TodayRows(nodes: group.children, store: store)
                    } header: {
                        DemoHeader(item: group.item)
                            .contextMenu {
                                DemoRowMenu(id: group.id, store: store)
                            }
                    }
                    .sectionActions {
                        DemoHeaderActions(id: group.id, store: store)
                    }
                }
            }
        }
        .contextMenu(forSelectionType: DemoItem.ID.self) { ids in
            if store.offersMenu(of: ids.first) {
                DemoRowMenu(id: ids.first, store: store)
            }
        } primaryAction: { ids in
            store.popover = ids.first.map(DemoPopover.rename)
        }
    }
}

#Preview {
    TodaySidebar(store: DemoStore(content: .looks, showsOutline: false))
        .listStyle(.sidebar)
        .frame(width: 220, height: 500)
}

//
//  DemoIconPopover.swift
//  SidebarOutlineDemo
//

import SwiftUI
import ZuttoClient

/// What is in the popover that changes a workspace's icon: Zutto's own, which stays open
/// while the person tries icons.
struct DemoIconPopover: View {
    let id: DemoItem.ID
    let store: DemoStore

    var body: some View {
        let item = store.item(id)

        WorkspaceIconPopover(
            icon: item.flatMap { WorkspaceIconChoice(symbol: $0.symbol) },
            color: item?.color,
            chooseIcon: { store.setIcon($0.symbol, of: id) },
            chooseColor: { store.setColor($0, of: id) },
            reset: { store.setIcon(WorkspaceIconChoice.defaultSymbol, of: id) }
        )
    }
}

#Preview {
    DemoIconPopover(id: "w1", store: DemoStore(content: .mixed, showsOutline: true))
}

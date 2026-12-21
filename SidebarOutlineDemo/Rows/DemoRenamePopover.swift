//
//  DemoRenamePopover.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The rename popover of a row, Zutto's own, up while the store says that the item is
/// being renamed.
struct DemoRenamePopover: ViewModifier {
    let item: DemoItem
    @Bindable var store: DemoStore

    func body(content: Content) -> some View {
        content
            .popover(isPresented: $store[isRenaming: item.id], arrowEdge: .trailing) {
                RenamePopover(text: item.name, placeholder: item.name) {
                    store.rename(item.id, to: $0)
                }
                .onAppear {
                    store.note("rename began \(item.id)")
                }
                .onDisappear {
                    store.note("rename ended \(item.id)")
                }
            }
    }
}

extension View {
    func demoRenamePopover(of item: DemoItem, store: DemoStore) -> some View {
        modifier(DemoRenamePopover(item: item, store: store))
    }
}

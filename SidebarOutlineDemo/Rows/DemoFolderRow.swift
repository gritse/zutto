//
//  DemoFolderRow.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// A folder's row with what Zutto's `FolderRow` has on it: the icon with its dot, the
/// count, the menu, the actions for VoiceOver with its focus, and the rename popover.
struct DemoFolderRow: View {
    let item: DemoItem
    @Bindable var store: DemoStore

    @AccessibilityFocusState private var hasVoiceOver: Bool

    var body: some View {
        Label {
            Text(item.name)
                .lineLimit(1)
        } icon: {
            FolderIcon(signal: item.signal)
        }
        .modifier(DemoRowStyle(count: item.count, isInOutline: store.showsOutline))
        .contentShape(.rect)
        .contextMenu {
            Button("Rename \(item.id)…") {
                store.renaming = item.id
            }

            Button("Delete \(item.id)") {
                store.remove(item.id)
            }
        }
        .accessibilityActions {
            Button("Focus Here") {
                store.note("action on \(item.id)")

                Task { hasVoiceOver = true }
            }
        }
        .accessibilityFocused($hasVoiceOver)
        .popover(isPresented: $store[isRenaming: item.id], arrowEdge: .trailing) {
            DemoRenamePopover(id: item.id, store: store)
        }
    }
}

#Preview {
    DemoFolderRow(item: DemoItem(id: "a", kind: .folder, name: "Infra"), store: DemoStore(content: .mixed, showsOutline: true))
        .padding()
        .frame(width: 220)
}

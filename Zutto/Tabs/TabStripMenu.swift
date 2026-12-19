//
//  TabStripMenu.swift
//  Zutto
//

import SwiftUI

/// The context menu of an entry of the tab strip: renaming and closing it and the tabs
/// around it, and, in a workspace whose split tabs can be arranged, Merge with ▸ the
/// other entries and Unsplit All.
struct TabStripMenu: View {
    let entry: TabStripEntry

    /// Opens the rename popover.
    let rename: () -> Void

    let send: (TabAction) -> Void

    var body: some View {
        Button("Rename…", action: rename)

        Button("Close Tab") {
            send(.closeEntryRequested)
        }

        Button("Close Other Tabs") {
            send(.closeOthersRequested)
        }
        .disabled(!entry.canCloseOthers)

        Button("Close Tabs to the Right") {
            send(.closeToTheRightRequested)
        }
        .disabled(!entry.canCloseToTheRight)

        if entry.offersArranging {
            Divider()

            Menu("Merge with") {
                ForEach(entry.mergeTargets) { target in
                    Button(target.label) {
                        send(.merge(with: target.id))
                    }
                }
            }
            .disabled(entry.mergeTargets.isEmpty)

            Button("Unsplit All") {
                send(.unsplitAll)
            }
            .disabled(!entry.canUnsplit)
        }
    }
}

#Preview {
    var entry = TabStripEntry.sample(1, shortcutHint: "⌘1")

    entry.offersArranging = true
    entry.mergeTargets = [TabStripMergeTarget(id: WorkspaceTab.ID(workspace: 1, number: 2), label: "Deploy")]

    return Menu("Tab") {
        TabStripMenu(entry: entry, rename: {}) { _ in }
    }
    .padding()
}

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

    /// The entries it can be merged with, as Merge with ▸ names them.
    let targets: [TabStripMergeTarget]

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
                ForEach(targets) { target in
                    Button(target.label) {
                        send(.merge(with: target.id))
                    }
                }
            }
            .disabled(targets.isEmpty)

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
    entry.mergeTargets = [WorkspaceTab.ID(workspace: 1, number: 2)]

    return Menu("Tab") {
        TabStripMenu(entry: entry, targets: [TabStripMergeTarget(id: WorkspaceTab.ID(workspace: 1, number: 2), label: "2. Deploy")], rename: {}) { _ in }
    }
    .padding()
}

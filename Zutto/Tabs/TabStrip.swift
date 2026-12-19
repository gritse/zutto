//
//  TabStrip.swift
//  Zutto
//

import SwiftUI

/// The row of a workspace's tabs, styled like the macOS window tab bar: equal-width
/// tabs across the full width, with a button to add one at the end.
///
/// A tab is never narrower than `TabStripLayout.minimumTabWidth`. When the tabs do not
/// fit at that width, the strip scrolls sideways, and it follows the selected tab so
/// that it is always in view.
struct TabStrip: View {
    /// The workspace's tabs as the strip shows them, in order.
    let entries: [TabStripEntry]

    /// The selected tab, which the strip keeps in view.
    var selection: WorkspaceTab.ID?

    /// What the entries' Merge with ▸ calls each entry.
    var mergeTargets: [TabStripMergeTarget] = []

    let send: (TabsAction) -> Void

    /// How tall a tab is. The "+" is a circle of that size.
    private static let tabHeight: CGFloat = 28

    /// The space above and below the tabs.
    private static let verticalPadding: CGFloat = 6

    /// How tall the strip is: a tab and the space around it.
    static let height = tabHeight + 2 * verticalPadding

    /// The tab whose rename popover is open.
    @State private var renaming: WorkspaceTab.ID?

    var body: some View {
        HStack(spacing: 6) {
            GeometryReader { bar in
                ScrollViewReader { scroll in
                    ScrollView(.horizontal) {
                        TabStripRow(
                            entries: entries,
                            tabWidth: TabStripLayout.tabWidth(
                                sharing: bar.size.width - TabStripItem.gap,
                                among: TabStripLayout.shares(of: entries)
                            ),
                            renaming: $renaming,
                            mergeTargets: mergeTargets,
                            send: send
                        )
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: selection, initial: true) {
                        withAnimation(.snappy) {
                            showSelection(with: scroll)
                        }
                    }
                    // A narrower window can push the selected tab out of view.
                    .onChange(of: bar.size.width) {
                        showSelection(with: scroll)
                    }
                }
            }
            .frame(height: Self.tabHeight)
            .background(.quinary.opacity(entries.isEmpty ? 0 : 1), in: .capsule)
            .clipShape(.capsule)

            NewTabButton(diameter: Self.tabHeight) {
                send(.newTab)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, Self.verticalPadding)
    }

    /// Scrolls no further than it takes to bring the whole selected tab into view.
    private func showSelection(with scroll: ScrollViewProxy) {
        guard let selection else {
            return
        }

        scroll.scrollTo(selection)
    }
}

#Preview("Signals") {
    TabStrip(
        entries: Workspace.sample(showing: [.working, .needsInput, .finished, .failed, .idle]).tabStripEntries(),
        send: { _ in }
    )
    .frame(width: 700)
}

#Preview {
    TabStrip(
        entries: Workspace.sample(tabs: [1, 2, 3, 4], selected: 4).tabStripEntries(),
        selection: WorkspaceTab.ID(workspace: 1, number: 4),
        send: { _ in }
    )
    .frame(width: 600)
}

#Preview("Scrolling") {
    TabStrip(
        entries: Workspace.sample(tabs: Array(1...30), selected: 17).tabStripEntries(),
        selection: WorkspaceTab.ID(workspace: 1, number: 17),
        send: { _ in }
    )
    .frame(width: 600)
}

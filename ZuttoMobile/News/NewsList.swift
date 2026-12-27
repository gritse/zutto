//
//  NewsList.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The tabs of all machines that want something of the person, by what they want. One that
/// failed or is done goes from here once its terminal was looked at.
struct NewsList: View {
    @Environment(ZuttoStore.self) private var store

    let openTab: (WorkspaceTab.ID) -> Void

    var body: some View {
        let sections = NewsSection.sections(of: store.tabsWithNews)

        List(sections) { section in
            Section {
                ForEach(section.tabs) { tab in
                    let workspace = store.workspace(tab.workspace)

                    NewsRow(
                        title: tab.label,
                        place: place(of: tab, in: workspace),
                        icon: ListRowIcon(of: tab, in: workspace),
                        since: tab.signalSince
                    ) {
                        openTab(tab.id)
                    }
                }
            } header: {
                Text(section.title)
            }
        }
        .animation(.default, value: store.tabsWithNews.map(\.id))
        .overlay {
            if sections.isEmpty {
                ContentUnavailableView {
                    Text("Nothing Needs You")
                } description: {
                    // What a machine has that is not reached nobody knows.
                    if store.machines.contains(where: { $0.standing != .connected }) {
                        Text("Not every machine is connected.")
                    }
                }
            }
        }
    }

    /// The workspace, and its machine where there are several.
    private func place(of tab: WorkspaceTab, in workspace: Workspace?) -> String {
        let machine = store.machines.count > 1 ? store.machine(tab.id.machine)?.name : nil

        return [workspace?.label, machine].compactMap(\.self).joined(separator: " · ")
    }
}

#Preview {
    NavigationStack {
        NewsList { _ in }
    }
    .environment(ZuttoStore.preview(.needsYou))
}

#Preview("Nothing") {
    NavigationStack {
        NewsList { _ in }
    }
    .environment(ZuttoStore.preview(.quiet))
}

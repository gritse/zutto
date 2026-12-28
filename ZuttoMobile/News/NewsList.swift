//
//  NewsList.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The tabs of all machines that want something of the person, by what they want, and those the
/// filter adds. One that failed or is done is no news once its terminal was looked at.
struct NewsList: View {
    @Environment(ZuttoStore.self) private var store

    let filter: NewsFilter
    let openTab: (WorkspaceTab.ID) -> Void
    let add: () -> Void

    var body: some View {
        let sections = filter.sections(in: store)

        List {
            if store.isDemo {
                DemoSection()
            }

            if store.storage == .notSaved {
                NotSavedSection()
            }

            if store.isDemo, store.machines.isEmpty {
                DemoIsEmptySection(add: add)
            }

            ForEach(sections) { section in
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
        }
        .animation(.default, value: sections.map { $0.tabs.map(\.id) })
        .overlay {
            // Without a machine nothing could need anybody.
            if sections.isEmpty, !store.machines.isEmpty {
                ContentUnavailableView {
                    Text(filter.added.isEmpty ? "Nothing Needs You" : "No Tabs")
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
        NewsList(filter: NewsFilter(isOn: true), openTab: { _ in }, add: {})
    }
    .environment(ZuttoStore.preview(.needsYou))
}

#Preview("Nothing") {
    NavigationStack {
        NewsList(filter: NewsFilter(isOn: true), openTab: { _ in }, add: {})
    }
    .environment(ZuttoStore.preview(.quiet))
}

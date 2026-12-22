//
//  WorkspacesState+SidebarNodes.swift
//  Zutto
//

import SidebarOutline

// The sidebar as its outline is handed it: what is under what, what is expanded, and
// where a drag may land.

nonisolated extension WorkspacesState {
    /// The rows of the sidebar: each group under its header, or, without groups, This
    /// Mac's workspaces and folders at the root. Workspaces alone are selected. A folder
    /// is dragged while its agent answers, and a click anywhere on its row collapses or
    /// expands it.
    var sidebarNodes: [OutlineNode<SidebarRow>] {
        let sections = sidebarSections

        guard isSidebarGrouped else {
            return sections.first?.items.map(Self.node) ?? []
        }

        return sections.map { section in
            OutlineNode(
                .header(section),
                kind: .header,
                isExpandable: true,
                isExpanded: !collapsedSections.contains(section.id),
                isSelectable: false,
                isDraggable: false,
                children: section.items.map(Self.node)
            )
        }
    }

    /// Where a drag in the sidebar may land now: in the groups whose agent answers, and
    /// in This Mac's of the old view, which is the window's own.
    var sidebarDropRule: SidebarDropRule {
        let sections = [SidebarSection.ID.thisMac] + machinesOffered.map { .machine($0.id) }

        return SidebarDropRule(
            openSections: Set(sections.filter { section in
                catalogMachine(ofSection: section).map(catalogAnswers(on:)) ?? (section == .thisMac)
            })
        )
    }

    private static func node(_ item: SidebarItem) -> OutlineNode<SidebarRow> {
        switch item {
        case .workspace:
            OutlineNode(.item(item))

        case .folder(let folder):
            OutlineNode(
                .item(item),
                isExpandable: true,
                isExpanded: folder.isExpanded,
                isSelectable: false,
                isDraggable: folder.canChange,
                togglesOnClick: true,
                children: folder.items.map(node)
            )
        }
    }
}

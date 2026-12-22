//
//  SidebarDropRule.swift
//  Zutto
//

import SidebarOutline

/// Where a drag in the sidebar lands, for the place under the pointer: the outline asks
/// while it goes on, draws its line or its highlight at the answer, and asks again with
/// that answer when the person lets go. `nil` refuses.
///
/// | Dragged | Under the pointer | It lands |
/// |---|---|---|
/// | any | another machine's group, or one whose agent does not answer | nowhere |
/// | any | above the first header, or on a collapsed one | nowhere |
/// | any | on another machine's header, at its edges too | nowhere |
/// | any | between two groups, from the row above | last in the one above, if that is expanded |
/// | any | on its own expanded header, at its edges too | first in its group |
/// | workspace | on a folder, or right under a collapsed one | last in it |
/// | workspace | on a workspace | before or after it, by the half |
/// | workspace | between rows, at any level | there |
/// | folder | on a folder or a workspace of the top level | before or after it, by the half |
/// | folder | anywhere among what is in a folder | right after the top-level folder |
///
/// So a folder never lands in another, and one that is in another, as a later Zutto may
/// make it, comes out to the top level. A drag of both kinds goes as a folder.
nonisolated struct SidebarDropRule: Equatable, Sendable {
    typealias Place = OutlinePlace<SidebarRowID>
    typealias Tree = OutlineTree<SidebarRowID>

    /// The groups that can be changed now.
    let openSections: Set<SidebarSection.ID>

    /// Where the drag lands. What is dragged and is gone from the tree by now counts for
    /// nothing, and a place that names a row that is gone is refused.
    func place(for drop: OutlineDrop<SidebarRowID>, in tree: Tree) -> Place? {
        let dragged = drop.dragged.filter(tree.contains)
        let sections = Set(dragged.map { section(of: $0, in: tree) })

        guard let section = sections.first, sections.count == 1, openSections.contains(section), !dragged.contains(where: \.isSection) else {
            return nil
        }

        var proposal = drop.proposal

        // At a header's upper edge the place is the end of the group above, but the pointer
        // is on the header all the same: on another machine's nothing lands, and the
        // dragged row's own is one place from edge to edge.
        if let over = drop.over, over.isSection {
            guard self.section(of: over, in: tree) == section else {
                return nil
            }

            proposal = .on(over)
        }

        guard isThere(proposal, dragging: dragged, in: tree) else {
            return nil
        }

        let place = dragged.contains(where: \.isFolder)
            ? folderPlace(for: proposal, isInUpperHalf: drop.isInUpperHalf, dragging: Set(dragged), in: tree)
            : workspacePlace(for: proposal, isInUpperHalf: drop.isInUpperHalf, dragging: Set(dragged), in: tree)

        guard let place, self.section(of: place, in: tree) == section else {
            return nil
        }

        return place
    }

    private func workspacePlace(for proposal: Place, isInUpperHalf: Bool, dragging dragged: Set<SidebarRowID>, in tree: Tree) -> Place? {
        switch proposal {
        case .on(let id) where id.isFolder:
            return proposal

        case .on(let id) where id.isWorkspace:
            return beside(id, isBefore: isInUpperHalf, dragging: dragged, in: tree)

        // What is dropped right under a collapsed folder would be out of sight at any
        // place in it: it is as if on the folder.
        case .between(let parent?, _) where parent.isFolder && !tree.isExpanded(parent):
            return .on(parent)

        case .on, .between:
            return groupPlace(for: proposal, dragging: dragged, in: tree)
        }
    }

    private func folderPlace(for proposal: Place, isInUpperHalf: Bool, dragging dragged: Set<SidebarRowID>, in tree: Tree) -> Place? {
        switch proposal {
        case .on(let id) where !id.isSection:
            let top = topmost(id, in: tree)

            return beside(top, isBefore: top == id && isInUpperHalf, dragging: dragged, in: tree)

        case .between(let parent?, _) where parent.isFolder:
            return beside(topmost(parent, in: tree), isBefore: false, dragging: dragged, in: tree)

        case .on, .between:
            return groupPlace(for: proposal, dragging: dragged, in: tree)
        }
    }

    /// The place on a header, between two groups or among the rows of an expanded parent,
    /// which are the same for a workspace and a folder.
    private func groupPlace(for proposal: Place, dragging dragged: Set<SidebarRowID>, in tree: Tree) -> Place? {
        switch proposal {
        case .on(let header):
            guard tree.isExpanded(header) else {
                return nil
            }

            return .between(parent: header, before: tree.children(of: header).first { !dragged.contains($0) })

        case .between(nil, let before) where tree.children(of: nil).contains(where: \.isSection):
            let groups = tree.children(of: nil)
            let above = groups.prefix { $0 != before }.last

            return above.flatMap { tree.isExpanded($0) ? .between(parent: $0, before: nil) : nil }

        case .between(let parent?, _) where !tree.isExpanded(parent):
            return nil

        case .between(let parent, let before?) where dragged.contains(before):
            return .between(parent: parent, before: tree.sibling(after: before, skipping: dragged))

        case .between:
            return proposal
        }
    }

    /// The place right before a row or right after it, with none of the dragged ones to
    /// go before, as they leave.
    private func beside(_ id: SidebarRowID, isBefore: Bool, dragging dragged: Set<SidebarRowID>, in tree: Tree) -> Place {
        let before = isBefore && !dragged.contains(id) ? id : tree.sibling(after: id, skipping: dragged)

        return .between(parent: tree.parent(of: id), before: before)
    }

    /// Whether the rows a place names are there, where it says, and none is dragged or in
    /// something dragged, which cannot go into itself.
    private func isThere(_ place: Place, dragging dragged: [SidebarRowID], in tree: Tree) -> Bool {
        let target: SidebarRowID?

        switch place {
        case .on(let id):
            target = id

        case .between(let parent, let before):
            guard before.map({ tree.children(of: parent).contains($0) }) ?? true else {
                return false
            }

            target = parent
        }

        guard let target else {
            return true
        }

        return tree.contains(target) && !dragged.contains { $0 == target || tree.isInside(target, $0) }
    }

    /// The row itself, or the folder at the top level of its group that it is in.
    private func topmost(_ id: SidebarRowID, in tree: Tree) -> SidebarRowID {
        var top = id

        while let parent = tree.parent(of: top), parent.isFolder {
            top = parent
        }

        return top
    }

    private func section(of place: Place, in tree: Tree) -> SidebarSection.ID {
        switch place {
        case .on(let id): section(of: id, in: tree)
        case .between(let parent, _): parent.map { section(of: $0, in: tree) } ?? .thisMac
        }
    }

    /// The group a row is in: its header's, or This Mac's where there are no headers.
    private func section(of id: SidebarRowID, in tree: Tree) -> SidebarSection.ID {
        let top = topmost(id, in: tree)

        if case .section(let section) = tree.parent(of: top) ?? top {
            return section
        }

        return .thisMac
    }
}

private nonisolated extension SidebarRowID {
    var isSection: Bool {
        if case .section = self { true } else { false }
    }

    var isWorkspace: Bool {
        if case .workspace = self { true } else { false }
    }

    var isFolder: Bool {
        if case .folder = self { true } else { false }
    }
}

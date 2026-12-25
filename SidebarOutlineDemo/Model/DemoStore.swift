//
//  DemoStore.swift
//  SidebarOutlineDemo
//

import Foundation
import Observation
import SidebarOutline
import ZuttoClient

/// The demo's state: what the sidebar shows, and what was done in it.
@Observable final class DemoStore {
    private(set) var groups: [DemoNode]
    private(set) var log: [String] = []

    /// Whether the sidebar is without headers.
    let isPlain: Bool

    /// Whether a bar is below the sidebar's rows.
    let hasBottomBar: Bool

    /// Which sidebar is shown: today's `List`, or the outline.
    var showsOutline: Bool

    var selection: DemoItem.ID? {
        didSet {
            note("selected \(selection ?? "nothing")")
        }
    }

    /// The popover that is up.
    var popover: DemoPopover?

    /// Counts the changes made by "Update".
    private var updates = 0

    init(content: DemoContent, showsOutline: Bool, hasBottomBar: Bool = false) {
        groups = content.groups
        isPlain = content == .plain
        self.showsOutline = showsOutline
        self.hasBottomBar = hasBottomBar
        selection = content == .looks ? "selected" : nil
    }

    /// Whether a group or a folder shows what is in it, to bind to.
    subscript(isExpanded id: DemoItem.ID) -> Bool {
        get { groups.node(id)?.isExpanded ?? false }
        set { setExpanded(id, newValue) }
    }

    /// Whether a popover is up in today's list, to bind to.
    subscript(shows popover: DemoPopover) -> Bool {
        get { self.popover == popover && !showsOutline }
        set { self.popover = newValue ? popover : nil }
    }

    /// The whole order, written short, which the UI tests read.
    var summary: String {
        groups.map(\.summary).joined(separator: " ")
    }

    func item(_ id: DemoItem.ID) -> DemoItem? {
        groups.node(id)?.item
    }

    func note(_ what: String) {
        log.append(what)
    }

    func setExpanded(_ id: DemoItem.ID, _ isExpanded: Bool) {
        groups.change(id) { $0.isExpanded = isExpanded }
        note((isExpanded ? "expanded " : "collapsed ") + id)
    }

    func rename(_ id: DemoItem.ID, to name: String) {
        groups.change(id) { $0.item.name = name }
        note("renamed \(id) to \(name)")
    }

    func setIcon(_ symbol: String, of id: DemoItem.ID) {
        groups.change(id) { $0.item.symbol = symbol }
        note("icon \(symbol) for \(id)")
    }

    func setColor(_ color: WorkspaceColor?, of id: DemoItem.ID) {
        groups.change(id) { $0.item.color = color }
        note("color for \(id)")
    }

    func remove(_ id: DemoItem.ID) {
        _ = groups.take(id)
        note("removed \(id)")
    }

    func move(_ ids: [DemoItem.ID], to place: OutlinePlace<DemoItem.ID>) {
        note("moved \(ids.joined(separator: " ")) \(place.summary)")

        var moved: [DemoNode] = []

        for id in ids {
            if let node = groups.take(id) {
                moved.append(node)
            }
        }

        switch place {
        case .on(let id):
            groups.change(id) { $0.children += moved }

        case .between(let parent, let before):
            // Without headers the root is the one group.
            groups.change(parent ?? groups[0].id) { node in
                let index = before.flatMap { id in node.children.firstIndex { $0.id == id } }

                node.children.insert(contentsOf: moved, at: index ?? node.children.count)
            }
        }
    }

    /// Only without headers is there a menu below the rows, as in Zutto.
    func offersMenu(of id: DemoItem.ID?) -> Bool {
        id != nil || isPlain
    }

    /// Whether tabs can be dropped onto an item: a workspace that is not the selected one.
    func takesTabs(_ id: DemoItem.ID) -> Bool {
        id != selection && groups.node(id)?.item.kind == .workspace
    }

    /// Tabs dropped onto a workspace.
    func drop(_ tabs: [DemoTab], on id: DemoItem.ID) {
        note("dropped tab \(tabs.map { "\($0.id)" }.joined(separator: " ")) on \(id)")
    }

    /// What another Zutto may do at any time: a count and a name change, and a workspace
    /// comes to the last group or goes again.
    func update() {
        updates += 1

        groups.change("w1") { $0.item.count = updates % 5 }
        groups.change("a1") { $0.item.name = "a1 · \(updates)" }

        if groups.take("new") == nil {
            groups[groups.count - 1].children.append(DemoNode(item: DemoItem(id: "new", kind: .workspace, name: "new")))
        }
    }
}

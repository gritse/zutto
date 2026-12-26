//
//  ShownOutline.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// The outline in a window that no one sees, with what its owner would keep: the nodes and
/// the selection, which change as the outline says and are shown again.
final class ShownOutline {
    static let dragType = NSPasteboard.PasteboardType("test.row")

    let coordinator: OutlineCoordinator<Entry, EntryRow>
    let window: NSWindow

    private(set) var nodes: [OutlineNode<Entry>]
    private(set) var selection: String?

    /// What the outline said, in words.
    private(set) var said: [String] = []

    /// Where the rows that were moved last landed.
    private(set) var landed: OutlinePlace<String>?

    var rule: (OutlineDrop<String>, OutlineTree<String>) -> OutlinePlace<String>? = { drop, _ in drop.proposal }

    var outline: OutlineView { coordinator.outline }

    /// - Parameter size: The sidebar's icon size the rows are first shown at.
    init(_ outline: [Outline], selection: String? = nil, height: CGFloat = 700, size: SidebarRowSize = .medium) {
        // The first window of a process needs the application to be there.
        _ = NSApplication.shared

        nodes = outline.map(\.node)
        self.selection = selection
        // Far from the Mac's real pointer.
        window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 220, height: height),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        coordinator = OutlineCoordinator { EntryRow(entry: $0) }
        coordinator.rowSize = size
        window.contentView = coordinator.scrollView

        coordinator.select = { [weak self] in
            self?.said.append("selected \($0)")
            self?.selection = $0
        }
        coordinator.actions.expansionChanged = { [weak self] id, isExpanded in
            self?.said.append((isExpanded ? "expanded " : "collapsed ") + id)
            self?.change(id) { $0.isExpanded = isExpanded }
        }
        coordinator.actions.move = OutlineMove(
            type: Self.dragType,
            rule: { [weak self] in self?.rule($0, $1) },
            perform: { [weak self] ids, place in
                self?.said.append("moved")
                self?.landed = place
                self?.move(ids, to: place)
            }
        )

        show()
    }

    // MARK: What is shown

    /// Shows other nodes, as when the app's state changed.
    func show(_ outline: [Outline], selection: String?? = nil) {
        nodes = outline.map(\.node)
        self.selection = selection ?? self.selection
        show()
    }

    func show() {
        coordinator.show(nodes, selection: selection)
        window.layoutIfNeeded()
    }

    /// The rows AppKit has, each with its level before it.
    var rows: [String] {
        (0..<outline.numberOfRows).map { row in
            "\(outline.level(forRow: row)) \(coordinator.id(of: outline.item(atRow: row)) ?? "?")"
        }
    }

    /// The rows there should be.
    var wantedRows: [String] {
        Self.rows(of: nodes, level: 0)
    }

    /// Where every row in sight has its content and its arrow: what is drawn, not what
    /// AppKit would answer.
    var places: [String] {
        let rows = outline.rows(in: outline.visibleRect)

        return (rows.location..<rows.location + rows.length).compactMap { row in
            guard let rowView = outline.rowView(atRow: row, makeIfNecessary: false) else {
                return nil
            }

            let cell = rowView.subviews.first { $0 is OutlineCell }
            let arrow = rowView.subviews.first { $0.identifier == NSOutlineView.disclosureButtonIdentifier }
            let id = coordinator.id(of: outline.item(atRow: row)) ?? "?"

            return "\(id) at \(cell?.frame.minX ?? -1) to \(cell?.frame.maxX ?? -1), arrow \(arrow?.frame.minX ?? -1), top \(rowView.frame.minY)"
        }
    }

    /// The items whose rows are lit, as a drop would land on them.
    var lit: [String] {
        (0..<outline.numberOfRows)
            .filter { outline.rowView(atRow: $0, makeIfNecessary: false)?.isTargetForDropOperation == true }
            .compactMap { coordinator.id(of: outline.item(atRow: $0)) }
    }

    var selectedRow: String? {
        coordinator.id(of: outline.item(atRow: outline.selectedRow))
    }

    /// The items whose rows show their buttons, a header its arrow too.
    var showingActions: [String] {
        (0..<outline.numberOfRows)
            .compactMap { coordinator.id(of: outline.item(atRow: $0)) }
            .filter { coordinator.cells[$0]?.look.showsActions == true }
    }

    /// How high each row is.
    var heights: [CGFloat] {
        (0..<outline.numberOfRows).map { outline.rect(ofRow: $0).height }
    }

    /// The picture of an item's row that a drag of it has.
    func dragPicture(of id: String) throws -> Data {
        let cell = try #require(coordinator.cells[id])
        let image = try #require(cell.draggingImageComponents.first?.contents as? NSImage)

        return try #require(image.tiffRepresentation)
    }

    /// An item's row as it is drawn now.
    func picture(of id: String) throws -> Data {
        let hosted = try #require(coordinator.cells[id]).hosted
        let picture = try #require(hosted.bitmapImageRepForCachingDisplay(in: hosted.bounds))

        hosted.cacheDisplay(in: hosted.bounds, to: picture)

        return try #require(picture.tiffRepresentation)
    }

    /// Gives these items' rows a button each.
    func offerActions(to ids: Set<String>) {
        coordinator.rowActions = OutlineRowActions(
            isOffered: { ids.contains($0.id) },
            content: { _ in AnyView(Button("New", systemImage: "plus.circle") {}.imageScale(.large)) }
        )
        show()
    }

    // MARK: What a person does

    func row(_ id: String) -> Int {
        coordinator.box(id).map { outline.row(forItem: $0) } ?? -1
    }

    func click(_ id: String) {
        outline.selectRowIndexes([row(id)], byExtendingSelection: false)
    }

    /// A drag that began on a row.
    func drag(_ id: String) -> FakeDrag {
        coordinator.dragBegan([coordinator.box(id) as Any])

        return FakeDrag(from: outline, type: Self.dragType)
    }

    /// Has the drag come to a point of the outline.
    @discardableResult func hover(_ drag: FakeDrag, x: CGFloat, y: CGFloat) -> NSDragOperation {
        drag.draggingLocation = outline.convert(NSPoint(x: x, y: y), to: nil)

        return outline.draggingUpdated(drag)
    }

    /// Moves the pointer onto an item's row, this far from the leading edge, or out of the
    /// outline, as AppKit tells the outline of it. It rests there until it is moved again.
    func point(at id: String?, x: CGFloat = 60) {
        let place = id.map { outline.convert(NSPoint(x: x, y: middle($0)), to: nil) } ?? NSPoint(x: -500, y: -500)

        outline.pointer = { place }
        outline.pointerMoved(isOver: id != nil)
    }

    func scroll(to y: CGFloat) {
        outline.scroll(NSPoint(x: 0, y: y))
        window.layoutIfNeeded()
    }

    /// Lets go. Says whether the outline took the rows.
    @discardableResult func drop(_ drag: FakeDrag) -> Bool {
        let isTaken = outline.prepareForDragOperation(drag) && outline.performDragOperation(drag)

        coordinator.dragEnded()
        outline.draggingEnded(drag)
        // AppKit expands a collapsed folder that took a drop: the owner shows that too.
        show()

        return isTaken
    }

    /// The edge between a row and the next one.
    func below(_ id: String) -> CGFloat {
        outline.rect(ofRow: row(id)).maxY
    }

    func middle(_ id: String) -> CGFloat {
        outline.rect(ofRow: row(id)).midY
    }

    // MARK: The owner's state

    private func move(_ ids: [String], to place: OutlinePlace<String>) {
        var moved: [OutlineNode<Entry>] = []

        for id in ids {
            nodes = Self.taking(id, from: nodes, into: &moved)
        }

        switch place {
        case .on(let id):
            change(id) { $0.children += moved }

        case .between(nil, let before):
            nodes.insert(contentsOf: moved, at: nodes.firstIndex { $0.item.id == before } ?? nodes.count)

        case .between(let parent?, let before):
            change(parent) { node in
                node.children.insert(contentsOf: moved, at: node.children.firstIndex { $0.item.id == before } ?? node.children.count)
            }
        }

        show()
    }

    private func change(_ id: String, _ change: (inout OutlineNode<Entry>) -> Void) {
        nodes = Self.changing(id, in: nodes, change)
    }

    private static func rows(of nodes: [OutlineNode<Entry>], level: Int) -> [String] {
        nodes.flatMap { node in
            ["\(level) \(node.item.id)"] + (node.isExpanded ? rows(of: node.children, level: level + 1) : [])
        }
    }

    private static func changing(
        _ id: String,
        in nodes: [OutlineNode<Entry>],
        _ change: (inout OutlineNode<Entry>) -> Void
    ) -> [OutlineNode<Entry>] {
        nodes.map { node in
            var node = node

            if node.item.id == id {
                change(&node)
            } else {
                node.children = changing(id, in: node.children, change)
            }

            return node
        }
    }

    private static func taking(
        _ id: String,
        from nodes: [OutlineNode<Entry>],
        into taken: inout [OutlineNode<Entry>]
    ) -> [OutlineNode<Entry>] {
        nodes.compactMap { node in
            var node = node

            guard node.item.id != id else {
                taken.append(node)

                return nil
            }

            node.children = taking(id, from: node.children, into: &taken)

            return node
        }
    }
}

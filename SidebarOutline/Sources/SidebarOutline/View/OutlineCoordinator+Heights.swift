//
//  OutlineCoordinator+Heights.swift
//  SidebarOutline
//

import AppKit

// The rows' heights. A row is as high as its SwiftUI view wants, and the outline is told so
// by the coordinator (`heightOfRowByItem`), never by AppKit's own measuring of the rows:
// that ties each cell to its row with constraints of AppKit's, which it does not keep true
// when a row moves to another level or its view wants another height.
extension OutlineCoordinator {
    /// A row's view may want another height. SwiftUI says so in the middle of its own
    /// work, and of AppKit's, so the rows are looked at once that is done.
    func sizeChanged(of id: ID) {
        let isFirst = resized.isEmpty

        resized.insert(id)

        guard isFirst else {
            return
        }

        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                self?.noteHeights()
            }
        }
    }

    /// Gives the rows whose views want another height that height, at once and without
    /// sliding, as a sidebar's `List` does when the sidebar's icon size changes.
    func noteHeights() {
        let ids = resized
        var rows = IndexSet()

        resized = []

        for id in ids {
            guard let cell = cells[id], cell.measureAgain(), let box = boxes[id] else {
                continue
            }

            let row = outline.row(forItem: box)

            if row >= 0 {
                rows.insert(row)
            }
        }

        guard !rows.isEmpty else {
            return
        }

        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        outline.noteHeightOfRows(withIndexesChanged: rows)
        NSAnimationContext.endGrouping()

        outline.followPointer()
        placePopover()
    }
}

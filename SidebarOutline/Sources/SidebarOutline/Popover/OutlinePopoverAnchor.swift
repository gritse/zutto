//
//  OutlinePopoverAnchor.swift
//  SidebarOutline
//

import SwiftUI

/// Nothing to see, with the popover beside it: it lies over the item's row, and not in it,
/// as AppKit takes a row that moves out of the window for a moment, which closes a popover
/// in the row and loses what was typed. An item without a row has no popover, and none
/// that waits for its row to come.
struct OutlinePopoverAnchor<ID: Hashable & Sendable>: View {
    let popover: OutlinePopover<ID>
    let place: OutlinePopoverPlace<ID>

    var body: some View {
        ZStack {
            if let id = place.id, let frame = place.frame {
                Color.clear
                    .popover(isPresented: popover.item.isThere, arrowEdge: .trailing) {
                        popover.content(id)
                    }
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)
                    .id(id)
            }
        }
        .onChange(of: hasNoRow, initial: true) {
            if hasNoRow {
                popover.item.wrappedValue = nil
            }
        }
    }

    /// Whether the popover is asked for and its item has no row to be beside.
    private var hasNoRow: Bool {
        place.id != nil && place.id == popover.item.wrappedValue && place.frame == nil
    }
}

extension Optional {
    /// Whether there is a value, to bind to: `false` takes it away.
    fileprivate var isThere: Bool {
        get { self != nil }
        set { self = newValue ? self : nil }
    }
}

#Preview {
    @Previewable @State var item: String? = "a"
    @Previewable @State var place = OutlinePopoverPlace<String>()

    OutlinePopoverAnchor(popover: OutlinePopover(item: $item, content: { AnyView(Text($0).padding()) }), place: place)
        .frame(width: 300, height: 100, alignment: .topLeading)
        .onAppear {
            place.id = "a"
            place.frame = CGRect(x: 10, y: 30, width: 80, height: 32)
        }
}

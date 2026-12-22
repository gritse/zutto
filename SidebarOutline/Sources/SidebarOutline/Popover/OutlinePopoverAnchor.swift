//
//  OutlinePopoverAnchor.swift
//  SidebarOutline
//

import SwiftUI

/// Nothing to see, with the popover beside it: it lies over what the popover points at,
/// and not in the row, as AppKit takes a row that moves out of the window for a moment,
/// which closes a popover in the row and loses what was typed. An item without a row has
/// no popover, and none that waits for its row to come.
struct OutlinePopoverAnchor<ID: Hashable & Sendable, Popover: Identifiable, Content: View>: View {
    @Binding var popover: Popover?

    let place: OutlinePopoverPlace<ID>
    let content: (Popover) -> Content

    var body: some View {
        ZStack {
            if let id = place.id, let frame = place.frame {
                Color.clear
                    .popover(item: $popover[only: id], arrowEdge: .trailing) { popover in
                        OutlinePopoverContent(isAtIcon: place.spot?.isIcon == true, content: content(popover))
                    }
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)
                    .id(id)
            }
        }
        .onChange(of: hasNoRow, initial: true) {
            if hasNoRow {
                popover = nil
            }
        }
    }

    /// Whether the popover is asked for and its item has no row to be beside.
    private var hasNoRow: Bool {
        place.id != nil && place.id == popover.map { AnyHashable($0.id) } && place.frame == nil
    }
}

extension Optional where Wrapped: Identifiable {
    /// The value while it is the one with this id, to bind to: the anchor of a popover that
    /// closes has no part in the next one.
    fileprivate subscript(only id: AnyHashable) -> Wrapped? {
        get {
            self.flatMap { AnyHashable($0.id) == id ? $0 : nil }
        }
        set {
            if self.map({ AnyHashable($0.id) == id }) == true {
                self = newValue
            }
        }
    }
}

#Preview {
    struct Entry: Identifiable {
        let id: String
    }

    @Previewable @State var popover: Entry? = Entry(id: "a")
    @Previewable @State var place = OutlinePopoverPlace<String>()

    return OutlinePopoverAnchor(popover: $popover, place: place) { Text($0.id).padding() }
        .frame(width: 300, height: 100, alignment: .topLeading)
        .onAppear {
            place.id = "a"
            place.frame = CGRect(x: 10, y: 30, width: 80, height: 32)
        }
}

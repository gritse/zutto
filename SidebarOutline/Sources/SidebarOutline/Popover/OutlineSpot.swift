//
//  OutlineSpot.swift
//  SidebarOutline
//

/// What a popover points at, always at its trailing edge.
public nonisolated enum OutlineSpot<ID: Hashable & Sendable>: Hashable, Sendable {
    /// The row of an item.
    case row(ID)

    /// The icon of the `Label` in the row of an item. The popover's content then has the
    /// icon's font, scale and colours, as that of a `.popover` on an icon in a `List`.
    /// A row without a `Label`, whose icon has no place, stands for it: the popover is
    /// beside the row then.
    case icon(ID)

    var id: ID {
        switch self {
        case .row(let id), .icon(let id): id
        }
    }

    var isIcon: Bool {
        if case .icon = self { true } else { false }
    }
}

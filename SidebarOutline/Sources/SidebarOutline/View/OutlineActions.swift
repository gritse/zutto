//
//  OutlineActions.swift
//  SidebarOutline
//

/// What the outline is told to do with what the person does in it, and what is around it.
struct OutlineActions<ID: Hashable & Sendable> {
    var expansionChanged: (ID, Bool) -> Void = { _, _ in }
    var doubleClicked: ((ID) -> Void)?
    var move: OutlineMove<ID>?
    var incoming: OutlineIncoming<ID>?
    var menu: OutlineMenu<ID>?
    var popover: OutlinePopover<ID>?

    /// Whether a bar is right below the outline.
    var hasBarBelow = false
}

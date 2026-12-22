//
//  OutlineActions.swift
//  SidebarOutline
//

import AppKit

/// What the outline is told to do with what the person does in it.
struct OutlineActions<ID: Hashable & Sendable> {
    var expansionChanged: (ID, Bool) -> Void = { _, _ in }
    var doubleClicked: ((ID) -> Void)?
    var move: OutlineMove<ID>?
    var popover: OutlinePopover<ID>?
    var refusesKeyboard = false
}

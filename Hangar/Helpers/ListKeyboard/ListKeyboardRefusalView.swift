//
//  ListKeyboardRefusalView.swift
//  Hangar
//

import AppKit

/// An invisible view that keeps the list it sits in from taking the keyboard: a click
/// in the list, on a row or beside one, leaves the keyboard with whatever had it, as a
/// click in Mail's sidebar does.
///
/// It tells the list's table to refuse to be first responder, once it is in one. The
/// table stays that way: it is the list's for as long as the list is there.
final class ListKeyboardRefusalView: NSView {
    /// Lets every click through to whatever lies beneath it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard window != nil else {
            return
        }

        enclosingTable?.refusesFirstResponder = true
    }

    /// The list's table this view is somewhere inside.
    private var enclosingTable: NSTableView? {
        var view = superview

        while let current = view {
            if let table = current as? NSTableView {
                return table
            }

            view = current.superview
        }

        return nil
    }
}

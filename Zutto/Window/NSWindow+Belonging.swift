//
//  NSWindow+Belonging.swift
//  Zutto
//

import AppKit

extension NSWindow {
    /// Whether it is a part of another window: a sheet or an alert on it, a popover, or the
    /// panel of colours, which only the settings open.
    var belongsToAnother: Bool {
        isSheet || parent != nil || self is NSColorPanel
    }

    /// Whether it is a window of the app beside Zutto's own and the settings, which have a
    /// view of ours that watches them.
    var isAnotherOne: Bool {
        !belongsToAnother && !(contentView?.hasKeyWatch ?? false)
    }
}

private extension NSView {
    var hasKeyWatch: Bool {
        self is WindowKeyWatchView || subviews.contains { $0.hasKeyWatch }
    }
}

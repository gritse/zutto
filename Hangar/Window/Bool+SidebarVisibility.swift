//
//  Bool+SidebarVisibility.swift
//  Hangar
//

import SwiftUI

extension Bool {
    /// "Is the sidebar hidden?" in the form a split view takes.
    ///
    /// It lets a view bind a split view's columns to a plain flag, with
    /// `$store.isSidebarHidden.sidebarVisibility`.
    var sidebarVisibility: NavigationSplitViewVisibility {
        get {
            self ? .detailOnly : .all
        }
        set {
            self = newValue == .detailOnly
        }
    }
}

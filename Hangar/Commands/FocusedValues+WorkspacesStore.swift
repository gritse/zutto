//
//  FocusedValues+WorkspacesStore.swift
//  Hangar
//

import SwiftUI

extension FocusedValues {
    /// The store of the window that has focus, so menu commands can send it actions.
    @Entry var workspacesStore: WorkspacesStore?
}

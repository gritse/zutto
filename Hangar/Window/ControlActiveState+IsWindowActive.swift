//
//  ControlActiveState+IsWindowActive.swift
//  Hangar
//

import SwiftUI

extension ControlActiveState {
    /// Whether the person is working in the window: it is the app's front window and the
    /// app is in front. A popover or an alert of the window does not take that away.
    var isWindowActive: Bool {
        self != .inactive
    }
}

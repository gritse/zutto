//
//  TitlebarStyle+BackgroundVisibility.swift
//  Hangar
//

import SwiftUI

extension TitlebarStyle {
    /// Whether the title bar draws its own background, in the form `toolbarBackgroundVisibility` takes.
    var backgroundVisibility: Visibility {
        switch self {
        case .transparent: .hidden
        case .native: .automatic
        }
    }
}

//
//  OutlineRowAccess.swift
//  SidebarOutline
//

import SwiftUI

/// What VoiceOver is told of a row that collapses and expands, as a sidebar's `List` tells
/// it: that it is a heading, which can be pressed.
struct OutlineRowAccess: ViewModifier {
    /// Collapses or expands the row.
    let toggle: () -> Void

    /// Opens the row's menu, or `nil` for an outline without menus.
    let showMenu: (() -> Void)?

    func body(content: Content) -> some View {
        let heading = content
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(.default, toggle)

        if let showMenu {
            heading
                .accessibilityAction(.showMenu, showMenu)
        } else {
            heading
        }
    }
}

//
//  OutlineRowAccess.swift
//  SidebarOutline
//

import SwiftUI

/// What VoiceOver is told of a row that collapses and expands, as a sidebar's `List` tells
/// it: that it is a heading, which can be pressed.
struct OutlineRowAccess: ViewModifier {
    /// Collapses or expands the row, or `nil` for a row that does neither.
    let toggle: (() -> Void)?

    func body(content: Content) -> some View {
        if let toggle {
            content
                .accessibilityAddTraits(.isHeader)
                .accessibilityAction(.default, toggle)
        } else {
            content
        }
    }
}

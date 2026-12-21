//
//  OutlineHeaderText.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// The text of a group's header as a sidebar's `List` has it, at every icon size.
struct OutlineHeaderText: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(Font(NSFont.preferredFont(forTextStyle: .subheadline) as CTFont).weight(.semibold))
            .foregroundStyle(.tertiary)
    }
}

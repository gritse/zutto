//
//  OutlineHeaderText.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// The text of a group's header as a sidebar's `List` has it, at every icon size.
struct OutlineHeaderText: ViewModifier {
    static var font: Font {
        Font(NSFont.preferredFont(forTextStyle: .subheadline) as CTFont).weight(.semibold)
    }

    func body(content: Content) -> some View {
        content
            .font(Self.font)
            .foregroundStyle(.tertiary)
    }
}

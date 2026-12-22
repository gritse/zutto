//
//  OutlineIconStyle.swift
//  SidebarOutline
//

import SwiftUI

/// How a sidebar's `List` has the icon of a row: large, a little bolder than the text, and
/// in the accent colour, with a grey of its own for what is `.secondary` in it.
struct OutlineIconStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .imageScale(.large)
            .fontWeight(.medium)
            .foregroundStyle(.tint, OutlineIconGrey())
    }
}

#Preview {
    Image(systemName: "folder")
        .modifier(OutlineIconStyle())
        .padding()
}

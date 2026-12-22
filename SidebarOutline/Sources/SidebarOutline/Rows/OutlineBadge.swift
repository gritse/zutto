//
//  OutlineBadge.swift
//  SidebarOutline
//

import SwiftUI

/// A small text at a row's trailing edge, as a sidebar's `List` draws a row's badge.
struct OutlineBadge: ViewModifier {
    let text: Text?

    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        HStack(spacing: 10) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)

            if let text {
                text
                    .font(.caption)
                    .foregroundStyle(appearsActive ? .secondary : .tertiary)
                    .padding(.trailing, 4)
            }
        }
    }
}

extension View {
    /// Shows a small text at the row's trailing edge, or none with `nil`: `.badge` shows
    /// nothing outside a `List`.
    public func outlineBadge(_ text: Text?) -> some View {
        modifier(OutlineBadge(text: text))
    }
}

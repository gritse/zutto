//
//  OutlineBadge.swift
//  SidebarOutline
//

import SwiftUI

/// A small text at a row's trailing edge, as a sidebar's `List` draws a row's badge.
struct OutlineBadge: ViewModifier {
    /// From the row's content to the badge, and from the badge to the end of the row.
    static let spaceBefore: CGFloat = 10
    static let spaceAfter: CGFloat = 4

    let text: Text?

    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.outlineHidesBadge) private var isHidden

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)

            if let text {
                // While the row's buttons are in its place it is clear and takes no room. It
                // stays in the row, as VoiceOver reads it whether the pointer is there or not.
                text
                    .font(.caption)
                    .foregroundStyle(isHidden ? AnyShapeStyle(.clear) : AnyShapeStyle(appearsActive ? .secondary : .tertiary))
                    .fixedSize()
                    .padding(.leading, Self.spaceBefore)
                    .padding(.trailing, Self.spaceAfter)
                    .frame(width: isHidden ? 0 : nil, alignment: .trailing)
                    .allowsHitTesting(!isHidden)
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether the row's badge is not drawn, as the row's buttons are in its place.
    @Entry var outlineHidesBadge = false
}

extension View {
    /// Shows a small text at the row's trailing edge, or none with `nil`: `.badge` shows
    /// nothing outside a `List`. The row's buttons take its place while they show
    /// (`SidebarOutline.rowActions`): a text with a colour of its own would be drawn under
    /// them all the same.
    public func outlineBadge(_ text: Text?) -> some View {
        modifier(OutlineBadge(text: text))
    }
}

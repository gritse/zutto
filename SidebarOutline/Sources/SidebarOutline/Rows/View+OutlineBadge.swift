//
//  View+OutlineBadge.swift
//  SidebarOutline
//

import SwiftUI

extension View {
    /// A small text at the row's trailing edge, or none with `nil`, as `.badge` draws it
    /// in a sidebar's `List`: that one shows nothing outside a `List`.
    public func outlineBadge(_ text: Text?) -> some View {
        HStack(spacing: 10) {
            self
                .frame(maxWidth: .infinity, alignment: .leading)

            if let text {
                text
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 4)
            }
        }
    }
}

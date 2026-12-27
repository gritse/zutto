//
//  EditingControls.swift
//  Zutto
//

import SwiftUI

/// A row while the list is edited, with what it can be done to: taken away on the left,
/// changed and dragged on the right. A row of a machine that takes no changes now has
/// none of it.
struct EditingControls<Label: View>: View {
    let name: String
    let isShown: Bool
    let removeWords: LocalizedStringResource
    let remove: () -> Void
    let edit: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: 12) {
            if isShown {
                Button { remove() } label: {
                    Image(systemName: "minus.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .red)
                        .font(.title3)
                        .frame(minWidth: 32, minHeight: 32)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text(removeWords))
            }

            label

            if isShown {
                Button { edit() } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(minWidth: 32, minHeight: 32)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text("Edit \(name)"))

                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.borderless)
    }
}

#Preview {
    List {
        EditingControls(name: "Storefront", isShown: true, removeWords: "Close Storefront", remove: {}, edit: {}) {
            ListRowLabel(title: "Storefront", icon: .symbol("cart", .blue), signal: nil)
        }
    }
}

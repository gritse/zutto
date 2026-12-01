//
//  TabDropHighlightModifier.swift
//  Hangar
//

import SwiftUI

/// How a workspace's row looks while a dragged tab is over it: as the sidebar's own
/// highlight of a row a drop would land on, which the sidebar draws only while the
/// pointer is over the row's margins. Over what the row shows, the row draws it.
///
/// The sidebar marks such a row, as it marks a selected one, by what it gives the row's
/// content: a more prominent background, which turns the label white, and its font at a
/// semibold weight. This does the same, behind and inside the row's content, and draws
/// the accent colour out to where the sidebar's highlight reaches.
struct TabDropHighlightModifier: ViewModifier {
    /// Whether a dragged tab is over the row and can be dropped there.
    let isOn: Bool

    /// The weight the sidebar gives the font of a selected or highlighted row, as read
    /// from the font it hands the row on macOS 27.
    private static let weight = Font.Weight.semibold

    /// How far the sidebar's highlight of a row reaches past what the row shows: at
    /// either end, and above and below. Measured against the sidebar's own on macOS 27.
    private static let horizontalOutset: CGFloat = 6
    private static let verticalOutset: CGFloat = 4

    private static let cornerRadius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .transformEnvironment(\.backgroundProminence) { prominence in
                if isOn {
                    prominence = .increased
                }
            }
            .transformEnvironment(\.font) { font in
                if isOn {
                    font = (font ?? .body).weight(Self.weight)
                }
            }
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: Self.cornerRadius)
                        .fill(.tint)
                        .padding(.horizontal, -Self.horizontalOutset)
                        .padding(.vertical, -Self.verticalOutset)
                }
            }
    }
}

#Preview {
    List {
        Label("Build server", systemImage: "terminal")
            .modifier(TabDropHighlightModifier(isOn: true))

        Label("Deploy", systemImage: "terminal")
            .modifier(TabDropHighlightModifier(isOn: false))
    }
    .listStyle(.sidebar)
    .frame(width: 220, height: 120)
}

//
//  OutlineLabelStyle.swift
//  SidebarOutline
//

import SwiftUI

/// A label as a sidebar's `List` lays it out: the icon in a column of its own, large and
/// a little bolder than the text, in the middle of the title's capital letters.
struct OutlineLabelStyle: LabelStyle {
    let metrics: OutlineRowMetrics

    /// Called with the icon's place in the row.
    let iconMoved: (CGRect) -> Void

    @Environment(\.displayScale) private var displayScale

    func makeBody(configuration: Configuration) -> some View {
        let capitals = metrics.font.capHeight
        let symbolCapitals = (capitals * displayScale).rounded() / displayScale

        HStack(alignment: .capitalsCenter, spacing: metrics.iconSpacing) {
            configuration.icon
                .modifier(OutlineIconStyle())
                // A symbol stands on the text's baseline as a letter does, its capitals
                // on whole pixels. Anything else has no baseline of its own.
                .alignmentGuide(.capitalsCenter) { icon in
                    icon[explicit: .firstTextBaseline].map { $0 - symbolCapitals / 2 } ?? icon[VerticalAlignment.center]
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .outlineRow) } action: { iconMoved($0) }
                .frame(width: metrics.iconColumn)

            configuration.title
                .alignmentGuide(.capitalsCenter) { $0[.firstTextBaseline] - capitals / 2 }
        }
    }
}

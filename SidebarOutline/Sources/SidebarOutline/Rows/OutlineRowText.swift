//
//  OutlineRowText.swift
//  SidebarOutline
//

import AppKit
import SwiftUI

/// The text of a row as a sidebar's `List` has it: semibold while the row is selected or
/// takes a drop.
struct OutlineRowText: ViewModifier {
    let metrics: OutlineRowMetrics
    let isStrong: Bool

    func body(content: Content) -> some View {
        content
            .font(Font(metrics.font as CTFont).weight(isStrong ? .semibold : .regular))
            .padding(.vertical, metrics.verticalPadding)
            .frame(minHeight: metrics.leastHeight)
    }
}

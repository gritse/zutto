//
//  VerticalAlignment+CapitalsCenter.swift
//  SidebarOutline
//

import SwiftUI

nonisolated extension VerticalAlignment {
    private enum CapitalsCenter: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[VerticalAlignment.center]
        }
    }

    /// The middle of a title's capital letters, and the middle of anything else.
    static let capitalsCenter = VerticalAlignment(CapitalsCenter.self)
}

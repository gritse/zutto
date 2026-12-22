//
//  View+WellBaseline.swift
//  Zutto
//

import SwiftUI

extension View {
    /// Gives a colour well, which has no text, the baseline of the label beside it: the
    /// well's middle is then the middle of the label's letters.
    func wellBaseline() -> some View {
        alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
    }
}

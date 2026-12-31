//
//  ChangedMark.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// The dot at a rule that is not as usual. Somebody who changed one rule keeps the others as they
/// were usual then, which only this shows.
struct ChangedMark: View {
    var body: some View {
        Image(systemName: "circle.fill")
            .font(.system(size: 7))
            .foregroundStyle(.orange)
            .accessibilityLabel(Text("Not as usual"))
    }
}

#endif

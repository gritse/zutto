//
//  FindNavigationButtons.swift
//  Hangar
//

import SwiftUI

/// The two arrows of the find bar: to the previous match and to the next one.
struct FindNavigationButtons: View {
    /// Whether there is anything to go to. Without a search text there is not.
    let isEnabled: Bool

    let navigate: (SearchDirection) -> Void

    var body: some View {
        ControlGroup {
            Button("Previous Match", systemImage: "chevron.left") {
                navigate(.previous)
            }

            Button("Next Match", systemImage: "chevron.right") {
                navigate(.next)
            }
        }
        .labelStyle(.iconOnly)
        .fixedSize()
        .disabled(!isEnabled)
    }
}

#Preview {
    VStack {
        FindNavigationButtons(isEnabled: true, navigate: { _ in })
        FindNavigationButtons(isEnabled: false, navigate: { _ in })
    }
    .padding()
}

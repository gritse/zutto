//
//  DemoSection.swift
//  Zutto
//

import SwiftUI

/// Said over the machines of the demo for as long as it is shown, with the way out of it.
struct DemoSection: View {
    @Environment(ShownStore.self) private var shown: ShownStore?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The largest text leaves no room beside the button.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout())

        Section {
            layout {
                Text("Demo: these machines are made up.")
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("Leave") { shown?.leaveDemo() }
                    .buttonStyle(.borderless)
                    .accessibilityHint(Text("Ends the demo"))
            }
        }
    }
}

#Preview {
    List {
        DemoSection()
    }
}

#Preview("The largest text") {
    List {
        DemoSection()
    }
    .dynamicTypeSize(.accessibility5)
}

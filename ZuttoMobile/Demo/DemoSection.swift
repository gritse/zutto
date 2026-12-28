//
//  DemoSection.swift
//  Zutto
//

import SwiftUI

/// Said over the machines of the demo for as long as it is shown, with the way out of it.
struct DemoSection: View {
    @Environment(ShownStore.self) private var shown: ShownStore?

    var body: some View {
        Section {
            HStack {
                Text("Demo: these machines are made up.")

                Spacer()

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

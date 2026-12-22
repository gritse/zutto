//
//  DemoDetail.swift
//  SidebarOutlineDemo
//

import SidebarOutline
import SwiftUI

/// What the UI tests and a person use beside the sidebar: which list is shown, the
/// changes that come from outside, the order as text, and the log.
struct DemoDetail: View {
    @Bindable var store: DemoStore

    /// Whether the outline changes five times a second.
    @State private var isUpdating = false

    @State private var typed = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Outline", isOn: $store.showsOutline)
                .accessibilityIdentifier("outline")

            HStack {
                Button("Update") {
                    store.update()
                }

                Toggle("Keep Updating", isOn: $isUpdating)

                SoonButton(title: "Remove w2 Soon") {
                    store.remove("w2")
                }

                SoonButton(title: "Move w1 Soon") {
                    store.move(["w1"], to: .on("A"))
                }
            }

            HStack {
                DemoTabs()

                Button("Select Last") {
                    store.selection = store.groups.lastWorkspace
                }
            }

            Text(store.summary)
                .accessibilityIdentifier("order")

            ScrollView {
                Text(store.log.suffix(40).joined(separator: "\n"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("log")
            }

            TextField("What has the keyboard, as Zutto's terminal does", text: $typed)
                .accessibilityIdentifier("typed")
        }
        .font(.callout.monospaced())
        .textSelection(.disabled)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: isUpdating) {
            while isUpdating, !Task.isCancelled {
                store.update()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }
}

#Preview {
    DemoDetail(store: DemoStore(content: .mixed, showsOutline: true))
        .frame(width: 500, height: 400)
}

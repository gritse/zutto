//
//  DemoDetail.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// What the UI tests and a person use beside the sidebar: which list is shown, the
/// changes that come from outside, the order as text, and the log.
struct DemoDetail: View {
    @Bindable var store: DemoStore

    /// Whether the outline changes five times a second.
    @State private var isUpdating = false

    /// Whether the updates began: a moment after "Update Later", so that a drag can be
    /// under way by then.
    @State private var isWaiting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Outline", isOn: $store.showsOutline)
                .accessibilityIdentifier("outline")

            HStack {
                Button("Update") {
                    store.update()
                }

                Toggle("Keep Updating", isOn: $isUpdating)

                Button("Remove w2 Soon") {
                    isWaiting = true
                }
            }

            Text(store.summary)
                .accessibilityIdentifier("order")

            ScrollView {
                Text(store.log.suffix(40).joined(separator: "\n"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("log")
            }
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
        .task(id: isWaiting) {
            guard isWaiting else {
                return
            }

            try? await Task.sleep(for: .seconds(2))
            store.remove("w2")
            isWaiting = false
        }
    }
}

#Preview {
    DemoDetail(store: DemoStore(content: .mixed, showsOutline: true))
        .frame(width: 500, height: 400)
}

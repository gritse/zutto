//
//  DemoIsEmptySection.swift
//  Zutto
//

import SwiftUI

/// What stands under the demo's notice once all of its machines were removed. The person's own list has the welcome
/// screen in its place.
struct DemoIsEmptySection: View {
    let add: () -> Void

    var body: some View {
        Section {
            ContentUnavailableView {
                Text("No Machines")
            } description: {
                Text("Add one to go on with the demo.")
                    .font(.subheadline)
            } actions: {
                Button("Add Machine") { add() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            }
            // In the list and not over it: with large text it would lie on the notice.
            .frame(minHeight: 380)
            .listRowBackground(Color.clear)
        }
    }
}

#Preview {
    List {
        DemoSection()
        DemoIsEmptySection {}
    }
}

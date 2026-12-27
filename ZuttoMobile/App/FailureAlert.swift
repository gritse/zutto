//
//  FailureAlert.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Says once, for the whole app, that a change was not made, as a machine can refuse one
/// after the list showed it. It waits while a sheet is open (`HoldsFailures`), so it goes
/// around everything that presents one.
struct FailureAlert: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    @State private var hold = FailureHold()

    func body(content: Content) -> some View {
        content
            .environment(hold)
            .alert("Not Done", item: failed) { _ in
                Button("OK") {}
            } message: { failed in
                Text(failed.explanation)
            }
    }

    private var failed: Binding<FailedChanges?> {
        Binding {
            hold.shown(store.failedChanges)
        } set: {
            store.failedChanges = $0
        }
    }
}

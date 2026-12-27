//
//  FailureAlert.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Says once, for the whole app, that a change was not made, as a machine can refuse one
/// after the list showed it.
struct FailureAlert: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store

        content.alert("Not Done", item: $store.failedChanges) { _ in
            Button("OK") {}
        } message: { failed in
            Text(failed.explanation)
        }
    }
}

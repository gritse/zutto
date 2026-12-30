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

    /// Which of the two notices is the next. Each notice that is put away has the other one say
    /// what failed meanwhile, as the engine has that at once: a notice goes by whether it has
    /// something to say, and heeds no other value while it has one, so one alone would say
    /// nothing of it.
    @State private var isSecondNext = false

    func body(content: Content) -> some View {
        content
            .environment(hold)
            .onChange(of: hold.isHeld, initial: true) { store.isUnderASheet(hold.isHeld) }
            .notice(of: failed(isNext: !isSecondNext))
            .notice(of: failed(isNext: isSecondNext))
    }

    private func failed(isNext: Bool) -> Binding<FailedChanges?> {
        let shown = isNext ? hold.shown(store.failedChanges) : nil

        return Binding {
            shown
        } set: {
            // Only what this one said, however often it says that it was put away.
            if $0 == nil, let shown, store.failedChanges == shown {
                store.failedChanges = nil
                isSecondNext.toggle()
            }
        }
    }
}

extension View {
    fileprivate func notice(of failed: Binding<FailedChanges?>) -> some View {
        alert("Not Done", item: failed) { _ in
            Button("OK") {}
        } message: { failed in
            Text(failed.explanation)
        }
    }
}

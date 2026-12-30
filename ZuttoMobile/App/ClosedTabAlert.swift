//
//  ClosedTabAlert.swift
//  Zutto
//

import SwiftUI

/// Says to whoever came for a tab by a notification that the tab was closed. It waits for the
/// sheet that gives way to the notification, as the notice of a change that failed does: one
/// that is asked for before the sheet is gone is never shown.
struct ClosedTabAlert: ViewModifier {
    @Environment(FailureHold.self) private var hold: FailureHold?

    @Binding var tabWasClosed: Bool

    func body(content: Content) -> some View {
        content.alert("This Tab Was Closed", isPresented: isShown) {
            Button("OK") {}
        } message: {
            Text("It is no longer on the machine.")
        }
    }

    private var isShown: Binding<Bool> {
        let isShown = tabWasClosed && hold?.isHeld != true

        return Binding {
            isShown
        } set: {
            if !$0, isShown {
                tabWasClosed = false
            }
        }
    }
}

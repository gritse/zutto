//
//  GhosttyImportAlerts.swift
//  Hangar
//

import SwiftUI

/// Asks, once, whether to copy the person's Ghostty settings, and says so when copying
/// failed.
struct GhosttyImportAlerts: ViewModifier {
    @Binding var isOffered: Bool

    /// Why copying failed, or `nil` while nothing has.
    @Binding var failure: String?

    let accept: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Use your Ghostty settings?", isPresented: $isOffered) {
                Button("Copy Settings", action: accept)

                Button("Not Now", role: .cancel) {}
            } message: {
                Text("Hangar can copy your Ghostty config and theme, once. After that the two are separate: later changes in Ghostty do not reach Hangar.")
            }
            .alert("The Ghostty settings were not copied", isPresented: $failure.isPresent, presenting: failure) { _ in
                Button("OK") {}
            } message: { failure in
                Text(failure)
            }
    }
}

#Preview("Offer") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(GhosttyImportAlerts(isOffered: .constant(true), failure: .constant(nil), accept: {}))
}

#Preview("Failure") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(
            GhosttyImportAlerts(
                isOffered: .constant(false),
                failure: .constant("The settings could not be written: the disk is full."),
                accept: {}
            )
        )
}

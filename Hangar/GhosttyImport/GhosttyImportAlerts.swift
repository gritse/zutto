//
//  GhosttyImportAlerts.swift
//  Hangar
//

import SwiftUI

/// Asks, once, whether to copy the person's Ghostty settings, and says what was copied
/// and left out, or that copying failed.
struct GhosttyImportAlerts: ViewModifier {
    @Binding var isOffered: Bool

    /// What was copied and left out, in words, or `nil` while nothing was copied.
    @Binding var summary: String?

    /// Why copying failed, or `nil` while nothing has.
    @Binding var failure: String?

    let accept: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Use your Ghostty settings?", isPresented: $isOffered) {
                Button("Copy Settings", action: accept)

                Button("Not Now", role: .cancel) {}
            } message: {
                Text("Hangar can copy the settings of your Ghostty config that it has, and your theme, once. After that the two are separate: later changes in Ghostty do not reach Hangar.")
            }
            .alert("Your Ghostty settings were copied", isPresented: $summary.isPresent, presenting: summary) { _ in
                Button("OK") {}
            } message: { summary in
                Text(summary)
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
        .modifier(GhosttyImportAlerts(isOffered: .constant(true), summary: .constant(nil), failure: .constant(nil), accept: {}))
}

#Preview("Summary") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(
            GhosttyImportAlerts(
                isOffered: .constant(false),
                summary: .constant(GhosttyImportSummary.sample.message),
                failure: .constant(nil),
                accept: {}
            )
        )
}

#Preview("Failure") {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(
            GhosttyImportAlerts(
                isOffered: .constant(false),
                summary: .constant(nil),
                failure: .constant("The settings could not be written: the disk is full."),
                accept: {}
            )
        )
}

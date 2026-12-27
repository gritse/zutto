//
//  HoldsFailures.swift
//  Zutto
//

import SwiftUI

/// Holds the notice of a failed change (`FailureAlert`) while this is on screen.
struct HoldsFailures: ViewModifier {
    @Environment(FailureHold.self) private var hold: FailureHold?

    @State private var holder = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { hold?.begin(holder) }
            .onDisappear { hold?.end(holder) }
    }
}

extension View {
    /// For the content of every sheet. An alert or a question needs none: the system lets
    /// the notice wait for those by itself.
    func holdsFailures() -> some View {
        modifier(HoldsFailures())
    }
}

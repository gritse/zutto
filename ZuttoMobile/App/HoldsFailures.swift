//
//  HoldsFailures.swift
//  Zutto
//

import SwiftUI

/// Holds the notice of a failed change (`FailureAlert`) while this is on screen, or while
/// what it presents is.
struct HoldsFailures: ViewModifier {
    @Environment(FailureHold.self) private var hold: FailureHold?

    let isOpen: Bool

    @State private var holder = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: isOpen, initial: true) {
                if isOpen {
                    hold?.begin(holder)
                } else {
                    hold?.end(holder)
                }
            }
            .onDisappear {
                hold?.end(holder)
            }
    }
}

extension View {
    /// For the content of a sheet, and for what presents an alert with a field.
    func holdsFailures(while isOpen: Bool = true) -> some View {
        modifier(HoldsFailures(isOpen: isOpen))
    }
}

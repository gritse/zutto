//
//  KeyTakeoverAlert.swift
//  Zutto
//

import SwiftUI

/// Asks whether a command takes keys that something else has.
struct KeyTakeoverAlert: ViewModifier {
    @Binding var takeover: KeyTakeover?
    let accept: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(takeover?.title ?? "", isPresented: $takeover.isPresent, presenting: takeover) { _ in
                Button("Use It", action: accept)

                Button("Cancel", role: .cancel) {}
            } message: { takeover in
                Text(takeover.message)
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(KeyTakeoverAlert(
            takeover: .constant(KeyTakeover(of: KeyStroke(.character("t"), modifiers: .command), for: .clearScreen, in: Keybindings())),
            accept: {}
        ))
}

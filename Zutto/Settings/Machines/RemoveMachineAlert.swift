//
//  RemoveMachineAlert.swift
//  Zutto
//

import SwiftUI

/// Asks before a machine's entry is taken out of the person's own file, as Zutto cannot
/// bring back what else is written in it.
struct RemoveMachineAlert: ViewModifier {
    let name: String
    @Binding var isPresented: Bool
    let remove: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("Remove “\(name)” from the list?", isPresented: $isPresented) {
                Button("Remove", role: .destructive, action: remove)

                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its entry is taken out of remotes.json, with everything written in it. The sessions on \(name) keep running. To only hide it, untick it instead.")
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(RemoveMachineAlert(name: "Playground", isPresented: .constant(true), remove: {}))
}

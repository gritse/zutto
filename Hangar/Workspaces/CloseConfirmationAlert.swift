//
//  CloseConfirmationAlert.swift
//  Hangar
//

import SwiftUI

/// Asks before closing a tab, a workspace or the window while something is still running in it.
struct CloseConfirmationAlert: ViewModifier {
    @Binding var isPresented: Bool

    let confirmation: CloseConfirmation?
    let confirm: () -> Void

    func body(content: Content) -> some View {
        content.alert(title, isPresented: $isPresented, presenting: confirmation) { _ in
            Button("Close", role: .destructive, action: confirm)

            Button("Cancel", role: .cancel) {}
        } message: { confirmation in
            Text(message(for: confirmation))
        }
    }

    private var title: LocalizedStringKey {
        switch confirmation?.target {
        case .workspace: "Close This Workspace?"
        case .window: "Close This Window?"
        case .tab, nil: "Close This Tab?"
        }
    }

    private func message(for confirmation: CloseConfirmation) -> LocalizedStringKey {
        let processes = confirmation.processNames.formatted(.list(type: .and))

        return switch confirmation.target {
        case .tab: "Closing this tab will end what is running in it: \(processes)."
        case .workspace: "Closing this workspace will end what is running in it: \(processes)."
        case .window: "Closing this window will end what is running in it: \(processes)."
        }
    }
}

#Preview("Tab") {
    Color.clear
        .frame(width: 400, height: 300)
        .modifier(
            CloseConfirmationAlert(
                isPresented: .constant(true),
                confirmation: CloseConfirmation(
                    target: .tab(WorkspaceTab.ID(workspace: 1, number: 1)),
                    processNames: ["claude"]
                ),
                confirm: {}
            )
        )
}

#Preview("Window") {
    Color.clear
        .frame(width: 400, height: 300)
        .modifier(
            CloseConfirmationAlert(
                isPresented: .constant(true),
                confirmation: CloseConfirmation(target: .window, processNames: ["claude", "vim", "sleep"]),
                confirm: {}
            )
        )
}

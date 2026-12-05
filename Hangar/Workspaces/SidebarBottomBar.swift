//
//  SidebarBottomBar.swift
//  Hangar
//

import SwiftUI

/// What is at the bottom of the sidebar: the "+" that adds a workspace, while the
/// window has no toolbar to hold it, and the warning about `remotes.json`, while
/// something is wrong with it. With neither, nothing is there.
struct SidebarBottomBar: View {
    /// Whether the "+" is here: the window has no toolbar.
    let showsNewWorkspaceButton: Bool

    /// The machines a workspace can be made on.
    var machines: [RemoteMachine] = []

    /// What is wrong with `remotes.json`, or `nil` when nothing is.
    var notice: RemotesNotice?

    /// Adds a workspace on this Mac.
    let add: () -> Void

    /// Adds a workspace on the machine of this name.
    var addOn: (RemoteMachine.ID) -> Void = { _ in }

    var body: some View {
        if showsNewWorkspaceButton || notice != nil {
            HStack(spacing: 0) {
                if showsNewWorkspaceButton {
                    SidebarNewWorkspaceButton(machines: machines, add: add, addOn: addOn)
                }

                Spacer(minLength: 0)

                if let notice {
                    RemotesNoticeButton(notice: notice)
                }
            }
        }
    }
}

#Preview("The button and a warning") {
    SidebarBottomBar(
        showsNewWorkspaceButton: true,
        machines: [.sample(name: "Playground")],
        notice: RemotesNotice(ignored: ["a second machine named \"Playground\""]),
        add: {}
    )
    .frame(width: 220)
}

#Preview("Only a warning") {
    SidebarBottomBar(showsNewWorkspaceButton: false, notice: RemotesNotice(failure: "remotes.json could not be read: not JSON"), add: {})
        .frame(width: 220)
}

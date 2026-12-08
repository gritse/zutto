//
//  SidebarBottomBar.swift
//  Hangar
//

import SwiftUI

/// What is at the bottom of the sidebar: the "+" that adds a workspace, while the
/// window has no toolbar to hold it, the warning about sessions that do not run in the
/// background, while Hangar's daemon is not in use, and the warning about
/// `remotes.json`, while something is wrong with it. With none of them, nothing is
/// there.
struct SidebarBottomBar: View {
    /// Whether the "+" is here: the window has no toolbar.
    let showsNewWorkspaceButton: Bool

    /// What is wrong with `remotes.json`, or `nil` when nothing is.
    var notice: RemotesNotice?

    /// Whether a workspace can be made where the selected one is: the "+" is greyed
    /// out otherwise.
    var canAdd = true

    /// Adds a workspace where the selected one is.
    let add: () -> Void

    var body: some View {
        if showsNewWorkspaceButton || notice != nil {
            HStack(spacing: 0) {
                if showsNewWorkspaceButton {
                    SidebarNewWorkspaceButton(action: add)
                        .disabled(!canAdd)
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
        notice: RemotesNotice(ignored: ["a second machine named \"Playground\""]),
        add: {}
    )
    .frame(width: 220)
}

#Preview("Only a warning") {
    SidebarBottomBar(showsNewWorkspaceButton: false, notice: RemotesNotice(failure: "remotes.json could not be read: not JSON"), add: {})
        .frame(width: 220)
}

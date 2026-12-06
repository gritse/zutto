//
//  DaemonNoticeButton.swift
//  Hangar
//

import SwiftUI

/// The warning at the bottom of the sidebar that is there while Hangar's daemon is
/// not in use, and sessions are started by the app itself. A click shows why.
struct DaemonNoticeButton: View {
    let notice: DaemonNotice

    /// Shows where Hangar's background activity is turned on and off.
    let openSettings: () -> Void

    @State private var isShowingDetails = false

    var body: some View {
        Button {
            isShowingDetails = true
        } label: {
            Label(DaemonNotice.title, systemImage: "moon.zzz")
                .labelStyle(.iconOnly)
                .foregroundStyle(.yellow)
                .padding(10)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(DaemonNotice.title)
        .popover(isPresented: $isShowingDetails, arrowEdge: .top) {
            DaemonNoticeView(notice: notice, openSettings: openSettings)
        }
    }
}

#Preview {
    DaemonNoticeButton(notice: DaemonNotice(trouble: .needsApproval), openSettings: {})
        .padding()
}

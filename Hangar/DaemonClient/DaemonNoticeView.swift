//
//  DaemonNoticeView.swift
//  Hangar
//

import SwiftUI

/// Why Hangar Agent's daemon is not in use, spelled out, and what that means for the
/// sessions that are started now. It is what the notice button's popover shows.
struct DaemonNoticeView: View {
    let notice: DaemonNotice

    var body: some View {
        Text(notice.message)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 360, alignment: .leading)
            .padding()
    }
}

#Preview("The daemon does not answer") {
    DaemonNoticeView(notice: DaemonNotice(trouble: .noAnswer))
}

#Preview("The agent could not be started") {
    DaemonNoticeView(notice: DaemonNotice(trouble: .failed(reason: "launchctl bootstrap ended with status 5: Input/output error")))
}

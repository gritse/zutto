//
//  DaemonNoticeView.swift
//  Hangar
//

import SwiftUI

/// Why Hangar's daemon is not in use, spelled out, and what that means for the
/// sessions that are started now. It is what the notice button's popover shows.
struct DaemonNoticeView: View {
    let notice: DaemonNotice

    /// Shows where Hangar's background activity is turned on and off.
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(notice.message)

            if notice.isAboutApproval {
                Button("Open Login Items Settings…", action: openSettings)
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 360, alignment: .leading)
        .padding()
    }
}

#Preview("Background activity is off") {
    DaemonNoticeView(notice: DaemonNotice(trouble: .needsApproval), openSettings: {})
}

#Preview("The daemon does not answer") {
    DaemonNoticeView(notice: DaemonNotice(trouble: .noAnswer), openSettings: {})
}

#Preview("The system refused the agent") {
    DaemonNoticeView(notice: DaemonNotice(trouble: .failed(reason: "The signature is not valid.")), openSettings: {})
}

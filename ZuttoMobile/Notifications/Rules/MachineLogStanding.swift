//
//  MachineLogStanding.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// Why there are no lines of a machine's log to show.
struct MachineLogStanding: View {
    let log: NotificationLog?

    var body: some View {
        if let problem = log?.problem {
            ContentUnavailableView {
                Label("No Log", systemImage: "text.alignleft")
            } description: {
                Text(problem.text)
            }
        } else if log?.state == .loaded, log?.lines.isEmpty == true {
            ContentUnavailableView("Nothing Written Down Yet", systemImage: "text.alignleft")
        } else {
            ProgressView()
        }
    }
}

#endif

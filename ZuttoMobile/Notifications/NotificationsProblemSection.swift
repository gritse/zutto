//
//  NotificationsProblemSection.swift
//  Zutto
//

import SwiftUI
import UIKit
import ZuttoEngine

/// What keeps notifications from coming, with what the person can do about it where they can do
/// something.
struct NotificationsProblemSection: View {
    @Environment(\.openURL) private var openURL

    let problem: Notifications.Problem

    var body: some View {
        Section {
            Label {
                Text(problem.text)
            } icon: {
                Image(systemName: problem == .demo ? "info.circle" : "exclamationmark.triangle")
                    .foregroundStyle(problem == .demo ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    .accessibilityHidden(true)
            }

            if problem == .denied {
                Button("Open Settings", systemImage: "gear") { openSettings() }
            }
        }
        .onChange(of: problem) {
            AccessibilityNotification.Announcement(String(localized: problem.text)).post()
        }
    }

    /// Straight to what this app may show, not to its settings as a whole.
    private func openSettings() {
        if let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(settings)
        }
    }
}

#Preview {
    Form {
        ForEach(Notifications.Problem.allCases, id: \.self) { problem in
            NotificationsProblemSection(problem: problem)
        }
    }
}

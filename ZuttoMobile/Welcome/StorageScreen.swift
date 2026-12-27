//
//  StorageScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What the app shows while the list of machines cannot be read: why, and the way on.
struct StorageScreen: View {
    let notice: StorageNotice

    /// Reads the list again, or sets a broken one aside, as the notice's action says.
    let goOn: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ConnectionNoticeSymbol(look: .problem)
                    .frame(height: 56)
                    .accessibilityHidden(true)

                Text("Your Machines Are Not Shown")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                Text(notice.text)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 480)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .safeAreaBar(edge: .bottom) {
            StorageButton(action: notice.action, goOn: goOn)
        }
    }
}

#Preview("Broken") {
    if let notice = StorageNotice(.unreadable(isFromANewerApp: false)) {
        StorageScreen(notice: notice) {}
    }
}

#Preview("Not now") {
    if let notice = StorageNotice(.notReadableNow) {
        StorageScreen(notice: notice) {}
    }
}

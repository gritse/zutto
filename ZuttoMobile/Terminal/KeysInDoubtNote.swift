//
//  KeysInDoubtNote.swift
//  Zutto
//

import SwiftUI

/// Said for a few seconds over a terminal that is there again: the keys that were typed just
/// before its connection went may be missing, which a password's prompt, as one, does not
/// show.
struct KeysInDoubtNote: View {
    static let time = Duration.seconds(5)

    let finish: () -> Void

    var body: some View {
        Label("The last keys may not have arrived.", systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.orange)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            // Read over a terminal's text, which glass alone lets through.
            .background(.background.opacity(0.85), in: .capsule)
            .glassEffect(in: .capsule)
            .padding(8)
            .allowsHitTesting(false)
            .onAppear {
                AccessibilityNotification.Announcement(String(localized: "The last keys may not have arrived.")).post()
            }
            .task {
                if (try? await Task.sleep(for: Self.time)) != nil {
                    finish()
                }
            }
    }
}

#Preview {
    KeysInDoubtNote {}
}

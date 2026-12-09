//
//  ImagePasteNoteView.swift
//  Hangar
//

import SwiftUI

/// What the window says about the images pasted into the selected tab, over the
/// bottom of its terminal: a short line in a capsule, which takes no clicks.
struct ImagePasteNoteView: View {
    let note: ImagePasteNote

    var body: some View {
        HStack(spacing: 6) {
            if note.isSending {
                ProgressView()
                    .controlSize(.small)
            }

            Text(note.text)
                .font(.callout)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .padding(.bottom, 12)
        .allowsHitTesting(false)
        // VoiceOver says it too: it is not where the focus is.
        .onAppear {
            announce()
        }
        .onChange(of: note) {
            announce()
        }
    }

    private func announce() {
        AccessibilityNotification.Announcement(note.text).post()
    }
}

#Preview("Sending") {
    ImagePasteNoteView(note: .sending(machine: "Work", count: 1))
        .padding()
}

#Preview("Too large") {
    ImagePasteNoteView(note: .failed(.tooLarge, machine: "Work", count: 1))
        .padding()
}

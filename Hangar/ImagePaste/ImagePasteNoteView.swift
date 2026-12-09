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
    }
}

#Preview("Sending") {
    ImagePasteNoteView(note: .sending(machine: "Work"))
        .padding()
}

#Preview("Too large") {
    ImagePasteNoteView(note: .failed(.tooLarge, machine: "Work"))
        .padding()
}

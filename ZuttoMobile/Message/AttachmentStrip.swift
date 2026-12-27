//
//  AttachmentStrip.swift
//  Zutto
//

import SwiftUI

/// The pictures and files of a message, over its text. The one that was added last is in
/// sight, or the one that is on its way.
struct AttachmentStrip: View {
    let attachments: [DraftAttachment]

    /// The place of the one that is on its way, or `nil`.
    let onItsWay: Int?

    let isSending: Bool
    let remove: (DraftAttachment.ID) -> Void

    @State private var position = ScrollPosition(idType: DraftAttachment.ID.self)

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(attachments) { attachment in
                    AttachmentSquare(attachment: attachment, remove: isSending ? nil : { remove(attachment.id) })
                }
            }
            .scrollTargetLayout()
            .padding(.top, 14)
            .padding(.leading, 12)
            .padding(.trailing, 18)
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .onChange(of: attachments.count) { old, new in
            // Whoever takes one out goes on looking at those beside it.
            if new > old {
                withAnimation { position.scrollTo(edge: .trailing) }
            }
        }
        .onChange(of: onItsWay) {
            if let onItsWay, attachments.indices.contains(onItsWay) {
                withAnimation { position.scrollTo(id: attachments[onItsWay].id) }
            }
        }
    }
}

#Preview {
    AttachmentStrip(attachments: (0..<8).map { _ in DraftAttachment(id: UUID()) }, onItsWay: nil, isSending: false) { _ in }
}

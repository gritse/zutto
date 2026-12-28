//
//  AttachmentSquare.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A picture or a file of a message, with what takes it out of it.
struct AttachmentSquare: View {
    static let size: CGFloat = 60

    let attachment: DraftAttachment

    /// `nil` while the message is on its way.
    let remove: (() -> Void)?

    var body: some View {
        content
            .frame(width: Self.size, height: Self.size)
            .background(.fill.secondary)
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel(attachment.name.isEmpty ? Text("Picture") : Text(attachment.name))
            .overlay(alignment: .topTrailing) {
                if let remove {
                    Button { remove() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(.black.opacity(0.65), in: .circle)
                            // As large as a finger needs it, and no larger than the room above the square and
                            // beside it: the circle is not in the middle of that.
                            .offset(x: 4, y: -4)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 14, y: -14)
                    .accessibilityLabel(attachment.name.isEmpty ? Text("Remove Picture") : Text("Remove \(attachment.name)"))
                    .accessibilityShowsLargeContentViewer()
                }
            }
    }

    @ViewBuilder private var content: some View {
        if let preview = attachment.preview {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
        } else if attachment.state == .preparing {
            ProgressView()
        } else {
            VStack(spacing: 2) {
                Image(systemName: "doc")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)

                Text(attachment.name)
                    .font(.system(size: 9))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
            }
            .padding(4)
        }
    }
}

#Preview {
    HStack(spacing: 14) {
        AttachmentSquare(attachment: DraftAttachment(id: UUID())) {}

        AttachmentSquare(
            attachment: DraftAttachment(
                id: UUID(),
                name: "Report 2026.pdf",
                state: .ready(MessageAttachment(file: URL(filePath: "/"), name: "Report 2026.pdf"))
            )
        ) {}
    }
}

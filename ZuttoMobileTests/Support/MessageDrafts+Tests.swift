//
//  MessageDrafts+Tests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

extension MessageDrafts {
    /// The fields of the made-up store a made-up terminal is of.
    static func of(_ terminal: TabTerminal) -> MessageDrafts {
        MessageDrafts(terminal.owner?.messages ?? Messages(files: MessageFiles(folder: URL(filePath: "/nowhere"))))
    }

    /// Attaches a file as one that was made ready.
    @discardableResult
    func attach(_ name: String, to tab: WorkspaceTab.ID) -> MessageAttachment {
        let file = MessageAttachment(file: URL(filePath: "/nowhere/" + name), name: name)

        messages.write(self[tab].text, with: (self[tab].message?.files ?? []) + [file], in: tab)

        return file
    }

    /// A message that was sent from a tab's field, and may not have arrived. What is in the field
    /// now stays there.
    func doubt(_ text: String, in tab: WorkspaceTab.ID) {
        let now = messages.inField(of: tab)

        // Nothing else comes back into the field meanwhile.
        messages.awaitFiles(true, in: tab)

        defer { messages.awaitFiles(false, in: tab) }

        messages.write(text, with: [], in: tab)

        guard let id = messages.inField(of: tab)?.id else {
            return
        }

        messages.begin(id, in: tab)
        messages.sent(id)
        messages.write(now?.text ?? "", with: now?.files ?? [], in: tab)
        messages.doubted([id])
    }
}

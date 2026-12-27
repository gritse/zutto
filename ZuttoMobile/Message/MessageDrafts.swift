//
//  MessageDrafts.swift
//  Zutto
//

import Observation
import ZuttoEngine

/// What is written in each tab and not sent yet, while the app runs.
@Observable
final class MessageDrafts {
    private var drafts: [WorkspaceTab.ID: MessageDraft] = [:]

    subscript(tab: WorkspaceTab.ID) -> MessageDraft {
        get {
            drafts[tab] ?? MessageDraft()
        }

        set {
            drafts[tab] = newValue
        }
    }
}

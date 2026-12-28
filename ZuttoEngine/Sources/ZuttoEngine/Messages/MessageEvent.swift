//
//  MessageEvent.swift
//  ZuttoEngine
//

/// Everything that can happen to a message.
nonisolated enum MessageEvent: Equatable, Sendable {
    // MARK: The person

    /// What is in a tab's field now.
    case write(String, files: [MessageAttachment], in: WorkspaceTab.ID)

    /// Files are being made ready for a tab's field, or none any more: it is not empty meanwhile.
    case awaitFiles(Bool, in: WorkspaceTab.ID)

    /// The message is on its way.
    case send(Message.ID)

    /// A message that was never in a tab's field is handed over whole.
    case handOver(String, in: WorkspaceTab.ID)

    /// The person does not want a message in doubt back, or a screen has it.
    case drop(Message.ID)

    /// What the last run left: written, or in doubt.
    case load([Message])

    // MARK: What becomes of it

    /// All of it was handed to the session.
    case sent(Message.ID)

    /// It was stopped, or it failed, whole or after a part of it.
    case notSent(Message.ID)

    /// The connection went, and these may not have arrived.
    case doubted([Message.ID])

    /// These arrived.
    case settled([Message.ID])

    /// These tabs are gone.
    case forget(Set<WorkspaceTab.ID>)
}

//
//  TabTerminal+Attachments.swift
//  ZuttoEngine
//

extension TabTerminal {
    /// Where a message with files is on its way, or what became of the last one; `nil` when there is none. It stays
    /// while the tab's screen is closed. Once it is `.sent` or `.failed`, set it `nil` when it was dealt with; no other
    /// value can be set.
    public var sending: MessageSending? {
        get {
            owner?.messages.sending(in: id)
        }

        set {
            if newValue == nil {
                owner?.messages.putAwayOutcome(in: id)
            }
        }
    }

    /// The oldest message that was sent just before the connection went and may not have arrived
    /// (`Messages.inDoubt(in:)`), for a screen with a field of its own to put back there, never over what the person has
    /// written since. Set it `nil` then; no other value can be set.
    public var messageInDoubt: Message? {
        get {
            owner?.messages.inDoubt(in: id)
        }

        set {
            if newValue == nil, let messageInDoubt {
                owner?.messages.putAway(messageInDoubt.id)
            }
        }
    }

    /// Stops a message whose files are still on their way: it is not sent, and what is there of them is removed. It is
    /// in the field again, to be changed. One that is being pasted goes on.
    public func stopSending() {
        owner?.sender.stop(id)
    }
}

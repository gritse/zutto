//
//  TabTerminal+Attachments.swift
//  ZuttoEngine
//

extension TabTerminal {
    /// Where a message with files is on its way, or what became of it; `nil` when there is none. It stays while the
    /// tab's screen is closed. Once it is `.sent` or `.failed`, set it `nil` when it was dealt with; no other value
    /// can be set.
    public var sending: MessageSending? {
        get {
            owner?.sendings[id]
        }

        set {
            guard newValue == nil, sending?.isUnderWay == false else {
                return
            }

            owner?.sendings[id] = nil
        }
    }

    /// Sends a message with files. They go to the tab's machine first, over the connection there is, and are kept
    /// there for a day in a folder only the account can read. Then Claude Code is pasted the path of each picture, one after
    /// the other with a moment between them, as it makes a picture of a path that is a paste of its own; then the
    /// paths of the other files with the text; and then Return. Any other program is pasted all of it at once,
    /// without Return.
    ///
    /// `true`: it is on its way, which `sending` says. Keep the message and the files until that is `.sent`: one that fails is
    /// not sent, and what the machine had of it already is removed there. `false`: refused, as the tab takes no
    /// input or another message is on its way, and nothing was sent.
    ///
    /// The tab has to stay open until it was pasted: one that was left meanwhile fails.
    @discardableResult
    public func send(_ message: String, with files: [MessageAttachment]) -> Bool {
        guard !files.isEmpty else {
            return send(message)
        }

        guard let owner, sending?.isUnderWay != true else {
            return false
        }

        guard takesInput else {
            refusedInputs += 1

            return false
        }

        owner.sender.send(message, with: files, to: id)

        return true
    }

    /// Stops a message whose files are still on their way: it is not sent, and what is there of them is removed. One
    /// that is being pasted goes on.
    public func stopSending() {
        owner?.sender.stop(id)
    }
}

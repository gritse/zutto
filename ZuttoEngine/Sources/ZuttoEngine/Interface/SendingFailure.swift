//
//  SendingFailure.swift
//  ZuttoEngine
//

public import Foundation

/// Why a message with files was not sent.
public nonisolated struct SendingFailure: Error, Hashable, Sendable {
    public let kind: Kind

    /// The machine's own words, where it said any: one line, without control characters.
    public let said: String?

    init(_ kind: Kind, said: String? = nil) {
        self.kind = kind
        self.said = said
    }

    public enum Kind: Hashable, Sendable {
        /// The machine is not connected.
        case notConnected

        /// The connection went, or the app was left, before every file was there.
        case lost

        /// The machine did not keep a file.
        case refused

        /// A file cannot be read on this phone any more.
        case unreadable

        /// A file has more than `MessageAttachment.byteLimit`.
        case tooLarge

        /// The files were there, and the tab was not open any more, or did not take what is typed.
        case tabNotOpen

        /// The message was for Claude Code, which does not run in the tab any more: its shell would have got the
        /// words. Nothing was pasted.
        case claudeCodeGone

        /// The tab was let go of while the parts were being pasted: some of them stand in the program's input, and
        /// no Return was pressed.
        case cutShort
    }

    /// The reason as a sentence.
    public var explanation: LocalizedStringResource {
        switch kind {
        case .notConnected: .engine("Not sent: the machine is not connected.")
        case .lost: .engine("Not sent: the connection was lost.")
        case .refused:
            if let said {
                .engine("Not sent: the machine did not keep a file (“\(said)”).")
            } else {
                .engine("Not sent: the machine did not keep a file.")
            }
        case .unreadable: .engine("Not sent: a file could not be read.")
        case .tooLarge: .engine("Not sent: a file is larger than 16 MB.")
        case .tabNotOpen: .engine("Not sent: the tab was closed or not connected.")
        case .claudeCodeGone: .engine("Not sent: Claude Code is not running in this tab any more.")
        case .cutShort: .engine("Only a part of it was pasted. Look at the terminal before you send it again.")
        }
    }
}

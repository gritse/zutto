//
//  MessageSending.swift
//  ZuttoEngine
//

/// Where a message with files is on its way.
public nonisolated enum MessageSending: Hashable, Sendable {
    /// The files go to the machine, one after the other: which one is on its way, from 0, of how many, and how much
    /// of it has arrived, from 0 to 1. Nothing was typed yet.
    case uploading(file: Int, of: Int, part: Double)

    /// All of them are there, and what the message is made of is pasted, part by part. It takes a few seconds at
    /// most, and cannot be stopped any more.
    case pasting

    /// It was handed over. Without the Return in a tab where no Claude Code runs, or not any more: what a Return does there nobody
    /// knows, and it is left to the person.
    case sent(pressedReturn: Bool)

    /// It was not sent.
    case failed(SendingFailure)

    /// Whether it is still on its way.
    public var isUnderWay: Bool {
        switch self {
        case .uploading, .pasting: true
        case .sent, .failed: false
        }
    }

    /// How much of it is done, from 0 to 1.
    public var progress: Double {
        switch self {
        case .uploading(let file, let count, let part): (Double(file) + part) / Double(max(count, 1))
        case .pasting, .sent: 1
        case .failed: 0
        }
    }
}

//
//  UnfinishedFiling.swift
//  ZuttoEngine
//

internal import Foundation

/// Where what the person did not finish is kept: `unfinished.json` (`UnfinishedFile`) and the
/// files of its messages, on the phone, or in memory for a test and a preview.
protocol UnfinishedFiling {
    /// Whether what is written is there in the next run.
    var outlivesTheRun: Bool { get }

    var messageFiles: MessageFiles { get }

    /// The bytes of the file, or `nil` when there is none.
    ///
    /// - Throws: When it is there, or may be, and was not handed out, as while the phone is
    ///   locked.
    func readUnfinished() throws -> Data?

    /// Writes the file whole, in place of the one there, locked with the phone. It is not behind
    /// then.
    func writeUnfinished(_ data: Data) throws

    /// Whether a message of the file was sent since, and that could not be written.
    var isUnfinishedBehind: Bool { get }

    /// Notes that, in a way that a full disk allows: the file has another name from then on.
    func markUnfinishedBehind() throws

    /// Moves the file out of the way, and the messages' files with it, as nothing else says
    /// whose they are. Deletes nothing.
    func setUnfinishedAside() throws
}

//
//  UnfinishedKeeper.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import ZuttoClient

/// Keeps what the person did not finish between two runs. Letters are written a second after
/// they were typed, everything else at once, and all of it when the app stops being in front.
///
/// It is not worth a question or a screen: a file that is broken or a newer app's is set aside,
/// with the messages' files, and one that cannot be written is tried again with the next change
/// and said in the log.
final class UnfinishedKeeper {
    /// What the file is to say now.
    var contents: () -> UnfinishedFile = { UnfinishedFile() }

    /// Receives what the last run left, before anything is written.
    var onRead: (UnfinishedFile) -> Void = { _ in }

    private let files: any UnfinishedFiling
    private let timing: any RetryTiming

    private enum Standing {
        /// The phone did not hand the file out yet: nothing is written, and none of the
        /// messages' files is taken for one that nobody needs.
        case unread

        case read

        /// It can neither be read nor be moved out of the way, and is left as it is.
        case leftAlone
    }

    private var standing = Standing.unread

    /// What the file says, as far as this run knows.
    private var written = UnfinishedFile()

    /// The letters that wait to be written.
    private var waiting: Task<Void, Never>?

    /// How long letters wait.
    static let delay = Duration.seconds(1)

    init(files: any UnfinishedFiling, timing: any RetryTiming) {
        self.files = files
        self.timing = timing
    }

    /// Reads what the last run left, once in a run: a phone that is locked hands it out later.
    func read() {
        guard standing == .unread else {
            return
        }

        var data: Data?

        guard attempt("handed out", { data = try files.readUnfinished() }) else {
            return
        }

        switch data.map({ KeptFormat.reading($0, as: UnfinishedFile.self) }) {
        case .found(let file):
            written = file
            onRead(file)

        case .unreadable, .closed:
            EngineLog.kept.error("What was not finished cannot be read, and is set aside")

            guard attempt("set aside", { try files.setUnfinishedAside() }) else {
                standing = .leftAlone

                return
            }

        case .missing, nil:
            break
        }

        standing = .read
        files.messageFiles.tidy(keeping: Set((written.messages + contents().messages).flatMap(\.files).map(\.id)))
        changed()
    }

    /// Moves what is kept out of the way with the list of machines it is for, and deletes nothing.
    /// What goes on being written is kept anew.
    func setAside() {
        stop()
        written = UnfinishedFile()
        standing = attempt("set aside") { try files.setUnfinishedAside() } ? .read : .leftAlone
    }

    /// Something was written, sent, or went.
    func changed() {
        let now = contents()

        guard standing == .read, now != written else {
            return
        }

        guard now.withoutWords == written.withoutWords else {
            write()

            return
        }

        guard waiting == nil else {
            return
        }

        waiting = Task { [weak self, timing] in
            guard (try? await timing.sleep(for: Self.delay)) != nil else {
                return
            }

            self?.write()
        }
    }

    /// Writes what is not written yet, at once.
    func write() {
        stop()

        let now = contents()

        guard standing == .read, now != written else {
            return
        }

        if attempt("written", { try files.writeUnfinished(try KeptFormat.bytes(of: now)) }) {
            written = now
        }
    }

    func stop() {
        waiting?.cancel()
        waiting = nil
    }

    /// An error is logged by where it is from and its number, as its words name files.
    private func attempt(_ what: String, _ work: () throws -> Void) -> Bool {
        do {
            try work()

            return true
        } catch {
            let error = error as NSError

            EngineLog.kept.error("What was not finished was not \(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")

            return false
        }
    }
}

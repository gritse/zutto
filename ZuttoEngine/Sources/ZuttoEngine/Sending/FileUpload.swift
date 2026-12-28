//
//  FileUpload.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

/// Keeps the files of one message on its machine, each through a program of its own on
/// the machine's connection, with the line the Mac app keeps an image with
/// (`FileStaging`).
final class FileUpload {
    private let way: PhoneAsker
    private let timing: any RetryTiming

    /// How long the machine may be silent before it is taken for gone, and how long it has to
    /// say where it kept a file that was sent whole.
    static let answerLimit = Duration.seconds(15)

    /// How long its answer behind a piece is waited for while other things arrive: it comes
    /// behind what programs printed before it.
    static let longestAnswer = Duration.seconds(60)

    init(way: PhoneAsker, timing: any RetryTiming) {
        self.way = way
        self.timing = timing
    }

    /// Whether the program that keeps a file said all it has to say.
    private final class Reader {
        var isOver = false
    }

    /// Keeps one file there, and says its path.
    ///
    /// A task that is cancelled sends no more of it, and the machine removes what it
    /// has. One that was sent whole by then is kept, and its path said, for whoever asked to
    /// have it removed.
    ///
    /// - Parameter onPart: Told how much of it has arrived, from 0 to 1.
    func keep(_ file: MessageAttachment, onPart: (Double) -> Void) async -> Result<String, SendingFailure> {
        guard let bytes = await Self.read(file.file) else {
            return .failure(SendingFailure(.unreadable))
        }

        guard bytes.count <= MessageAttachment.byteLimit else {
            return .failure(SendingFailure(.tooLarge))
        }

        guard await way.whenOpen() == nil else {
            return .failure(SendingFailure(.notConnected))
        }

        let kind = file.isPicture ? FileStaging.Kind.image : .file(name: URL(filePath: file.name).deletingPathExtension().lastPathComponent)
        let token = String(format: "%08x", UInt32.random(in: .min ... .max))
        let program: any MachineProgram

        do {
            program = try await way.run(line: FileStaging.keep(kind, extension: file.fileExtension, bytes: bytes.count, token: token))
        } catch {
            return .failure(SendingFailure(error == .sessionsRefused ? .refused : .lost))
        }

        let transport = program.transport
        let reader = Reader()

        let reading = Task {
            var printed: [UInt8] = []

            for await chunk in transport.received {
                printed += chunk
            }

            reader.isOver = true

            return printed
        }

        guard await send(bytes, to: transport, reader: reader, onPart: onPart) else {
            transport.close()

            return .failure(SendingFailure(.lost))
        }

        let (how, said) = await program.ending(within: Self.answerLimit)

        transport.close()

        let path = FileStaging.path(in: String(decoding: await reading.value, as: UTF8.self))

        if how == .exited(SessionExitStatus.done), let path {
            return .success(path)
        }

        // It may be there all the same.
        if let path {
            remove([path])
        }

        guard case .exited = how else {
            return .failure(SendingFailure(.lost))
        }

        return .failure(SendingFailure(.refused, said: RemoteStatus.reason(in: said)))
    }

    /// Sends the bytes piece by piece, each once the machine answered behind the one
    /// before.
    ///
    /// - Returns: Whether all of them were sent, or the program there ended before it
    ///   had them, which says why itself.
    private func send(_ bytes: [UInt8], to transport: any WireTransport, reader: Reader, onPart: (Double) -> Void) async -> Bool {
        var pace = UploadPace()
        var sent = 0

        /// Waits until the machine answered behind what was sent.
        func answered() async -> Bool {
            let begin = timing.now

            await transport.drained()

            guard await way.answers(silence: Self.answerLimit, within: Self.longestAnswer) else {
                way.doubt()

                return false
            }

            pace.took(timing.now - begin)

            return true
        }

        guard await answered() else {
            return false
        }

        while sent < bytes.count, !reader.isOver {
            guard !Task.isCancelled else {
                return false
            }

            let end = min(sent + pace.size, bytes.count)

            transport.send(Array(bytes[sent..<end]))
            sent = end

            guard await answered() else {
                return false
            }

            onPart(Double(sent) / Double(bytes.count))
        }

        return true
    }

    /// Removes files that are kept there, behind whoever asked. On a connection that is
    /// gone nobody can, and none is made for it: the next file that is kept there after a
    /// day removes them.
    func remove(_ paths: [String]) {
        guard !paths.isEmpty else {
            return
        }

        Task { [way] in
            guard let program = try? await way.run(line: FileStaging.remove(paths)) else {
                return
            }

            _ = await program.ending(within: Self.answerLimit)
            program.transport.close()
        }
    }

    /// The bytes of a file on this phone, at most one over the limit, read away from the
    /// main actor.
    @concurrent
    private nonisolated static func read(_ file: URL) async -> [UInt8]? {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return nil
        }

        defer {
            try? handle.close()
        }

        guard let data = try? handle.read(upToCount: MessageAttachment.byteLimit + 1) else {
            // An empty file has nothing to read, and is one all the same.
            return (try? handle.offset()) == 0 ? [] : nil
        }

        return Array(data)
    }
}

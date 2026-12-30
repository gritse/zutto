//
//  PushProgram.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// `zutto-session push`: sends one message and ends (`PushHelper` starts it). It reads the
/// message from its standard input, one line of JSON (`PushMessage`), tries once,
/// and prints what came of it, a `PushAnswer` as JSON.
///
/// Whoever starts it is the same file, so that the two lines are no protocol between two
/// versions: they may change with any.
///
/// It leaves with `_exit` and with its session still there: letting go of one that spoke
/// HTTPS ends the process on Linux (`PushSender`), and so could what runs at an ordinary
/// exit.
nonisolated enum PushProgram {
    /// The most that is read of a message: a body, where it goes and what is around them.
    static let inputLimit = 16 << 10

    static func run(certificates: [String]? = Platform.certificateFiles) async -> Never {
        // It has a phone's address in its memory, which a crash would leave on the disk.
        var nothing = rlimit()

        setrlimit(RLIMIT_CORE, &nothing)

        // It is started from the file its agent runs, whose name the system would show.
        Platform.nameThisProcess(SessionProgram.toolName)

        let sender = PushSender()
        let answer = await answer(from: STDIN_FILENO, sender: sender, certificates: certificates)
        let line = (try? JSONEncoder().encode(answer)) ?? Data()

        _ = line.withUnsafeBytes { Platform.write(STDOUT_FILENO, $0.baseAddress, $0.count) }

        withExtendedLifetime(sender) {
            _exit(EX_OK)
        }
    }

    /// Reads the message and makes the one try.
    ///
    /// A machine without certificates is told from the files: the error of a try is the one
    /// a certificate of an unknown authority has, too.
    ///
    /// - Parameter certificates: Where the certificates of authorities can be, or `nil`
    ///   where the system keeps them otherwise.
    static func answer(from input: Int32, sender: any PushSending, certificates: [String]?) async -> PushAnswer {
        guard let line = await firstLine(of: input),
              let message = try? JSONDecoder().decode(PushMessage.self, from: line)
        else {
            return .refused("unreadable")
        }

        if message.endpoint.scheme == "https", let certificates, !certificates.contains(where: isThere) {
            return .noCertificates
        }

        return await sender.send(message)
    }

    /// The first line of a pipe, without its end, or `nil` when there is none within the
    /// limit.
    private static func firstLine(of input: Int32) async -> Data? {
        // Nothing is ever sent: the null device stands for the other direction.
        let transport = DescriptorTransport(reading: input, writing: open("/dev/null", O_WRONLY | O_CLOEXEC), readLimit: inputLimit)
        var line = Data()

        defer {
            transport.close()
        }

        for await bytes in transport.received {
            line.append(contentsOf: bytes)

            if let end = line.firstIndex(of: UInt8(ascii: "\n")) {
                return line[..<end]
            }
        }

        return nil
    }

    /// Whether a file is there and has something in it that this user can read.
    private static func isThere(_ path: String) -> Bool {
        guard let file = FileHandle(forReadingAtPath: path) else {
            return false
        }

        defer {
            try? file.close()
        }

        return ((try? file.read(upToCount: 1)) ?? nil)?.isEmpty == false
    }
}

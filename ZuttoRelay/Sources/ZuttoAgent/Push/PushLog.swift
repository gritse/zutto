//
//  PushLog.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The lines that say why a phone was told, or why not, in a file beside the phones'
/// (`CatalogPlace.pushLog`), for the person alone: text to read, which no program does.
///
/// ```
/// 2026-12-31 22:31:04.120 +0100  tab 8F3A0C52 finished, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 12 s ago
/// ```
///
/// It is cut when it is too long, and a file that cannot be written stops nothing: what is lost
/// then is lost.
@MainActor
final class PushLog {
    /// How many lines and bytes it has at most, and how many lines are left when it is cut.
    nonisolated static let mostLines = 4_000
    nonisolated static let mostBytes = 512 * 1_024
    nonisolated static let keptLines = 2_000

    /// How many bytes a line has at most.
    nonisolated static let longestLine = 300

    /// How many lines whoever asks is handed at most.
    nonisolated static let mostAsked = 500

    private let file: CatalogFile
    private let log: SessionLog

    /// How many lines the file has, once that was counted.
    private var count: Int?

    /// Whether the last lines were not written, or not whole, which is said once.
    private var isBroken = false

    init(file: CatalogFile, log: SessionLog) {
        self.file = file
        self.log = log
    }

    private var path: String {
        file.place.pushLog
    }

    /// Adds lines, each with its moment by the clock a person reads, in milliseconds since 1970.
    func write(_ lines: [(at: Int, text: String)]) {
        guard !lines.isEmpty else {
            return
        }

        let bytes = lines.flatMap { Self.line($0.text, at: $0.at) }
        let isTorn = (count == nil || isBroken) && !endsWithItsLine

        if let error = append((isTorn ? [UInt8(ascii: "\n")] : []) + bytes) {
            if !isBroken {
                log.error("Why phones are told could not be written to \(path): \(String(cString: strerror(error)))")
            }

            isBroken = true

            return
        }

        isBroken = false
        count = (count ?? read().count - lines.count) + lines.count
        cut()
    }

    /// The last lines, the newest last.
    func last(_ number: Int) -> [String] {
        read().suffix(min(max(number, 0), Self.mostAsked)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// - Returns: The system's error when it could not.
    private func append(_ bytes: [UInt8]) -> Int32? {
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)

        guard descriptor >= 0 else {
            return errno
        }

        defer {
            Platform.close(descriptor)
        }

        let written = bytes.withUnsafeBytes { Foundation.write(descriptor, $0.baseAddress, $0.count) }

        return written == bytes.count ? nil : written < 0 ? errno : ENOSPC
    }

    /// Whether the last line is whole, as it is not after a disk was full in the middle of it.
    private var endsWithItsLine: Bool {
        FileManager.default.contents(atPath: path)?.last.map { $0 == UInt8(ascii: "\n") } ?? true
    }

    private func read() -> [Data.SubSequence] {
        (FileManager.default.contents(atPath: path) ?? Data()).split(separator: UInt8(ascii: "\n"))
    }

    private func cut() {
        var information = stat()
        let size = stat(path, &information) == 0 ? Int(information.st_size) : 0

        guard count ?? 0 > Self.mostLines || size > Self.mostBytes else {
            return
        }

        let kept = read().suffix(Self.keptLines)

        if file.replace(path, with: kept.flatMap { Array($0) + [UInt8(ascii: "\n")] }) == nil {
            count = kept.count
        }
    }

    /// A line as it is written, never longer than it may be, cut between two characters and with a
    /// sign that it was.
    nonisolated static func line(_ text: String, at moment: Int) -> [UInt8] {
        var line = "\(time(moment))  \(text)"

        if line.utf8.count >= longestLine {
            while line.utf8.count >= longestLine - "…".utf8.count {
                line.removeLast(max((line.utf8.count - longestLine) / 4, 1))
            }

            line += "…"
        }

        return Array(line.utf8) + [UInt8(ascii: "\n")]
    }

    /// A moment as the clock on the wall of this machine says it, with how far that is from UTC.
    private nonisolated static func time(_ moment: Int) -> String {
        var seconds = time_t(moment / 1_000)
        var parts = tm()

        localtime_r(&seconds, &parts)

        let offset = Int(parts.tm_gmtoff) / 60

        return String(
            format: "%04d-%02d-%02d %02d:%02d:%02d.%03d %@%02d%02d",
            Int(parts.tm_year) + 1_900, Int(parts.tm_mon) + 1, Int(parts.tm_mday), Int(parts.tm_hour), Int(parts.tm_min), Int(parts.tm_sec), moment % 1_000,
            offset < 0 ? "-" : "+", abs(offset) / 60, abs(offset) % 60
        )
    }
}

//
//  PushLogTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The file with why phones were told: its lines, who may read it, that it never grows without an
/// end, and that one that cannot be written stops nothing.
@MainActor
struct PushLogTests {
    private let folder: TemporaryFolder
    private let log: PushLog
    private let recorded = LogLines()

    init() throws {
        folder = try TemporaryFolder()
        log = PushLog(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), log: recorded.log)
    }

    private var path: String {
        folder.url.path + "/push.log"
    }

    private var text: String {
        (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }

    @Test func linesHaveTheirMomentAndAreForThePersonAlone() throws {
        log.write([(1_798_570_000_120, "one"), (1_798_570_001_000, "two")])
        log.write([(1_798_570_002_000, "three")])

        let lines = text.split(separator: "\n")

        #expect(lines.count == 3)
        #expect(lines[0].hasSuffix("  one"))
        #expect(lines[0].wholeMatch(of: #/\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.120 [+-]\d{4}  one/#) != nil)
        #expect(log.last(2) == lines.suffix(2).map(String.init))
        #expect(try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int) == 0o600)

        // The moment is the one that was meant, whatever zone this machine is in.
        let format = DateFormatter()

        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS Z"
        #expect(format.date(from: String(lines[1].dropLast("  two".count)))?.timeIntervalSince1970 == 1_798_570_001)
    }

    @Test func lineHasALengthAndEndsBetweenCharacters() {
        let long = PushLog.line(String(repeating: "é", count: 400), at: 0)

        #expect(long.count <= PushLog.longestLine)
        #expect(long.last == UInt8(ascii: "\n"))
        #expect(String(validating: long, as: UTF8.self) != nil)
        #expect(String(decoding: long, as: UTF8.self).hasSuffix("é…\n"))
        #expect(PushLog.line("", at: 0).count > 20)
    }

    /// At its most it is cut to the last half, also when another run of the agent wrote the most of
    /// it.
    @Test func fileIsCutToItsLastLines() {
        for part in 0..<8 {
            log.write((0..<500).map { (0, "line \(part * 500 + $0)") })
        }

        #expect(text.split(separator: "\n").count == PushLog.mostLines)

        let next = PushLog(file: CatalogFile(place: CatalogPlace(folder: folder.url.path)), log: recorded.log)

        next.write([(0, "line 4000")])

        let lines = text.split(separator: "\n")

        #expect(lines.count == PushLog.keptLines)
        #expect(lines.first?.hasSuffix(" line 2001") == true)
        #expect(lines.last?.hasSuffix(" line 4000") == true)
        #expect(next.last(.max).count == PushLog.mostAsked)
        #expect(next.last(-1) == [])
    }

    /// A disk that was full in the middle of a line, in this run of the agent or the one before: the
    /// next line is one of its own.
    @Test func lineBehindATornOneIsItsOwn() throws {
        try Data("2026-12-31 half a li".utf8).write(to: URL(fileURLWithPath: path))
        log.write([(0, "one")])
        log.write([(0, "two")])

        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)

        #expect(lines.count == 4)
        #expect(lines[0] == "2026-12-31 half a li")
        #expect(lines[1].hasSuffix("  one"))
        #expect(lines[2].hasSuffix("  two"))
    }

    @Test func fileThatCannotBeWrittenStopsNothingAndIsSaidOnce() throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
        log.write([(0, "one")])
        log.write([(0, "two")])
        #expect(recorded.lines.count { $0.contains("push.log") } == 1)
        #expect(log.last(9) == [])
        try FileManager.default.removeItem(atPath: path)
        log.write([(0, "three")])
        #expect(log.last(9).count == 1)
    }
}

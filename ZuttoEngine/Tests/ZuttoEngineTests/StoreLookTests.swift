//
//  StoreLookTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// How large the terminals' text is, from one run to the next.
@MainActor
struct StoreLookTests {
    private let bench = Bench()

    private func text(of data: Data?) -> String? {
        data.map { String(decoding: $0, as: UTF8.self) }
    }

    @Test func theSizeIsThereInTheNextRun() async {
        let store = await bench.store()

        #expect(store.terminalTextSize == 13)
        #expect(bench.files.look == nil)

        store.terminalTextSize = 17
        #expect(text(of: bench.files.look) == "{\"format\":1,\"text_size\":17}\n")

        let next = await bench.store()

        #expect(next.terminalTextSize == 17)
    }

    @Test(arguments: [(3, 9), (9, 9), (24, 24), (400, 24)])
    func aSizeIsKeptWithinWhatCanBeRead(asked: Int, kept: Int) async {
        let store = await bench.store()

        store.terminalTextSize = asked
        #expect(store.terminalTextSize == kept)

        bench.files.look = Data("{\"format\":1,\"text_size\":\(asked)}".utf8)
        #expect(await bench.store().terminalTextSize == kept)
    }

    /// Not handed out while the phone was not unlocked yet: read again when the app is in front.
    @Test func aFileThatIsNotHandedOutIsReadLater() async {
        bench.files.look = Data(#"{"format":1,"text_size":17}"#.utf8)
        bench.files.isLookClosed = true

        let store = await bench.store()

        #expect(store.terminalTextSize == 13)

        bench.files.isLookClosed = false
        store.becameActive()
        #expect(store.terminalTextSize == 17)
    }

    /// Changed before the file was handed out: the change counts, and is kept once it is known whose file that is.
    @Test(arguments: [true, false])
    func aChangeBeforeTheFileIsHandedOutCounts(isFromANewerApp: Bool) async {
        let before = Data((isFromANewerApp ? #"{"format":2}"# : #"{"format":1,"text_size":17}"#).utf8)

        bench.files.look = before
        bench.files.isLookClosed = true

        let store = await bench.store()

        store.terminalTextSize = 20
        #expect(bench.files.look == before)

        bench.files.isLookClosed = false
        store.becameActive()
        #expect(store.terminalTextSize == 20)
        #expect(text(of: bench.files.look) == (isFromANewerApp ? #"{"format":2}"# : "{\"format\":1,\"text_size\":20}\n"))
    }

    @Test func whatANewerAppWroteIsNotWrittenOver() async {
        let newer = Data(#"{"format":2,"text_size":"large"}"#.utf8)

        bench.files.look = newer

        let store = await bench.store()

        store.terminalTextSize = 17
        #expect(store.terminalTextSize == 17)
        #expect(bench.files.look == newer)

        // One that is broken is as good as none.
        bench.files.look = Data("{".utf8)

        let other = await bench.store()

        #expect(other.terminalTextSize == 13)
        other.terminalTextSize = 17
        #expect(text(of: bench.files.look) == "{\"format\":1,\"text_size\":17}\n")
    }

    @Test func aPhoneThatIsFullKeepsItForThisRun() async {
        bench.files.failsToWrite = true

        let store = await bench.store()

        store.terminalTextSize = 17
        #expect(store.terminalTextSize == 17)
        #expect(store.storage == .ready)
    }
}

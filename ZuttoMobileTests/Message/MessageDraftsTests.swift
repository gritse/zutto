//
//  MessageDraftsTests.swift
//  ZuttoMobileTests
//

import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// A written message on its way to a terminal.
@MainActor
struct MessageDraftsTests {
    @Test func aMessageThatIsTakenLeavesTheField() {
        let drafts = MessageDrafts()
        let terminal = TabTerminal.preview()

        drafts[terminal.id].write("run the tests")

        #expect(drafts.send(to: terminal))
        #expect(drafts[terminal.id].text.isEmpty)
    }

    @Test(arguments: [TerminalCover.reconnecting(nil), .reconnecting(Trouble(.noAnswer)), .shownElsewhere])
    func aMessageThatIsRefusedStaysInTheField(cover: TerminalCover) {
        let drafts = MessageDrafts()
        let terminal = TabTerminal.preview(cover: cover)

        drafts[terminal.id].write("run the tests")

        #expect(!drafts.send(to: terminal))
        #expect(drafts[terminal.id].text == "run the tests")
    }
}

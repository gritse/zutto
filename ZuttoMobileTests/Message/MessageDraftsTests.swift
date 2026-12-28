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
        let terminal = TabTerminal.preview()
        let drafts = MessageDrafts.of(terminal)

        drafts.write("run the tests", in: terminal.id)

        #expect(drafts.send(to: terminal))
        #expect(drafts[terminal.id].text.isEmpty)
    }

    @Test(arguments: [TerminalCover.reconnecting(nil), .reconnecting(Trouble(.noAnswer)), .shownElsewhere])
    func aMessageThatIsRefusedStaysInTheField(cover: TerminalCover) {
        let terminal = TabTerminal.preview(cover: cover)
        let drafts = MessageDrafts.of(terminal)

        drafts.write("run the tests", in: terminal.id)

        #expect(!drafts.send(to: terminal))
        #expect(drafts[terminal.id].text == "run the tests")
    }
}

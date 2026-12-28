//
//  AttachmentChoiceTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoMobile

/// What the sheet hands to a message.
struct AttachmentChoiceTests {
    private func sources(_ names: String...) -> [AttachmentSource] {
        names.map { .file(URL(filePath: "/" + $0)) }
    }

    /// They were dropped when the camera, all photos or a file was used beside them.
    @Test func tickedPhotosComeFirstAndAreNeverDropped() {
        let choice = AttachmentChoice(room: 5, ticked: sources("a", "b"))

        #expect(choice.adding(sources("c")).map(\.name) == ["a", "b", "c"])
        #expect(choice.adding([]).map(\.name) == ["a", "b"])
    }

    @Test func theTickedOnesTakeRoom() {
        #expect(AttachmentChoice(room: 5, ticked: sources("a", "b")).roomBeside == 3)
        #expect(AttachmentChoice(room: 2, ticked: sources("a", "b")).roomBeside == 0)
        #expect(AttachmentChoice(room: 1, ticked: sources("a", "b")).roomBeside == 0)
    }
}

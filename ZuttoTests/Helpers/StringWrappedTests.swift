//
//  StringWrappedTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

/// A text broken into lines between its words, for a terminal, which breaks a line
/// that is too long wherever it ends.
struct StringWrappedTests {
    @Test func textThatFitsIsOneLine() {
        #expect("The machine was not reached.".wrapped(toWidth: 80) == ["The machine was not reached."])
        #expect("exactly ten".wrapped(toWidth: 11) == ["exactly ten"])
    }

    @Test func textThatDoesNotFitIsBrokenBetweenWords() {
        #expect("The machine was not reached.".wrapped(toWidth: 12) == ["The machine", "was not", "reached."])
    }

    /// No line starts or ends with a blank, and none is longer than the width.
    @Test func linesHaveNoBlanksAtTheirEndsAndFitTheWidth() {
        let text = "This tab's session could not be started: The machine was not reached (ssh: connect to host 192.0.2.1 port 22: Network is unreachable)."
        let lines = text.wrapped(toWidth: 40)

        #expect(lines.joined(separator: " ") == text)
        #expect(lines.allSatisfy { $0.count <= 40 && !$0.hasPrefix(" ") && !$0.hasSuffix(" ") })
        #expect(lines.count == 4)
    }

    /// There is nowhere better to break a word that is longer than a line.
    @Test func wordThatIsLongerThanALineIsCutWhereTheLineEnds() {
        #expect("see /a/very/long/path now".wrapped(toWidth: 8) == ["see", "/a/very/", "long/pat", "h now"])
    }

    @Test func severalBlanksBetweenWordsAreOne() {
        #expect("a  b   c".wrapped(toWidth: 3) == ["a b", "c"])
    }

    /// A view without a size has no width to break at.
    @Test(arguments: [0, -1])
    func widthThatIsNoWidthGivesTheTextAsItIs(width: Int) {
        #expect("a b c".wrapped(toWidth: width) == ["a b c"])
    }

    @Test func emptyTextIsOneEmptyLine() {
        #expect("".wrapped(toWidth: 10) == [""])
    }
}

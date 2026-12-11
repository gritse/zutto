//
//  ViewlessTerminal+Expecting.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay

// What the tests of the paint share: a terminal painted into a fresh one, and the
// check that the two are where each other is.

/// A terminal that read `text`, and a fresh one that read the first one's paint.
func painted(_ text: String, cols: Int = 80, rows: Int = 24) -> (source: ViewlessTerminal, fresh: ViewlessTerminal) {
    let source = ViewlessTerminal(cols: cols, rows: rows)

    source.feed(text)

    return (source, .painted(with: source.paint()))
}

/// Both terminals read `text`, and have to end up the same.
func expectSame(
    _ source: ViewlessTerminal,
    _ fresh: ViewlessTerminal,
    after text: String = "",
    sourceLocation: SourceLocation = #_sourceLocation
) {
    source.feed(text)
    fresh.feed(text)

    #expect(fresh.screen == source.screen, sourceLocation: sourceLocation)
    #expect(fresh.alternateScreen == source.alternateScreen, sourceLocation: sourceLocation)
    #expect(fresh.cursor == source.cursor, sourceLocation: sourceLocation)
    #expect(fresh.inputState == source.inputState, sourceLocation: sourceLocation)
    #expect(fresh.restorableState == source.restorableState, sourceLocation: sourceLocation)
    #expect(fresh.answers == source.answers, sourceLocation: sourceLocation)
    #expect(fresh.fingerprint == source.fingerprint, sourceLocation: sourceLocation)
}

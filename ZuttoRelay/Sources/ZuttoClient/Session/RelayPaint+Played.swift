//
//  RelayPaint+Played.swift
//  Zutto
//

import ZuttoProtocol

public nonisolated extension RelayPaint {
    /// The paint of a session that is played, for whoever plays one outside this
    /// package, as an app's made-up data does: one step, a screen's bytes in a grid,
    /// with no title and nothing a program reports. A real paint is the session
    /// side's to build (`RelayPainter`).
    static func played(cols: Int, rows: Int, bytes: [UInt8]) -> RelayPaint {
        RelayPaint(
            steps: [RelayPaintStep(cols: cols, rows: rows, bytes: bytes)],
            programStatus: [],
            isShowingAlternateScreen: false
        )
    }
}

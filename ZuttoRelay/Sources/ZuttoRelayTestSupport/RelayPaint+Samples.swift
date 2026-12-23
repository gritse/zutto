//
//  RelayPaint+Samples.swift
//  ZuttoTests
//

@testable import ZuttoProtocol
@testable import ZuttoRelay

extension RelayPaint {
    /// A paint of two steps, as under a full-screen program after the window's size
    /// changed, with a title, a status record and a fingerprint.
    static var sample: RelayPaint {
        var fingerprint = ViewlessTerminal().fingerprint

        fingerprint.screen = .max
        fingerprint.alternateScreen = 2
        fingerprint.cursor = 0x0123_4567_89AB_CDEF

        return RelayPaint(
            steps: [
                RelayPaintStep(cols: 80, rows: 24, bytes: Array("behind".utf8)),
                RelayPaintStep(cols: 120, rows: 40, bytes: Array("\u{1B}[?1049hin front".utf8)),
            ],
            title: "~/work",
            programStatus: [RelayProgramStatus(id: "", state: .working, app: "claude")],
            isShowingAlternateScreen: true,
            fingerprint: fingerprint,
            uncompared: [.screen]
        )
    }
}

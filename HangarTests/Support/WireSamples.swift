//
//  WireSamples.swift
//  HangarTests
//

@testable import Hangar

extension WireHello {
    /// A `hello` of version 1 with a fixed emulator, so that a test does not depend on
    /// the SwiftTerm it was built with.
    static let sample = WireHello(version: 1, minVersion: 1, features: [], emulator: "SwiftTerm+6d86d9f71f35:")
}

extension ShellStart {
    static let sample = ShellStart(
        executable: "/bin/zsh",
        environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"],
        name: "-zsh",
        directory: "/Users/me"
    )
}

extension TerminalSize {
    /// 120 columns and 40 rows on a Retina display.
    static let sample = TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36)
}

extension RelayPaint {
    /// A paint of two steps, as under a full-screen program after the window's size
    /// changed, with a title, a status record and a fingerprint.
    static var sample: RelayPaint {
        var fingerprint = HeadlessTerminal().fingerprint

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

extension [WireFrame] {
    /// What a window makes of these frames, read one by one as a session sent them.
    ///
    /// - Parameters:
    ///   - emulator: The emulator the window reads with.
    ///   - maxPaint: The most bytes the window takes for one paint.
    func events(
        emulator: String = WireHello.sample.emulator,
        maxPaint: Int = SessionEventDecoder.maxPaint
    ) throws -> [SessionEvent] {
        var decoder = SessionEventDecoder(emulator: emulator, maxPaint: maxPaint)

        return try compactMap { frame in
            try decoder.decode(frame)
        }
    }

    /// What a session makes of these frames, read one by one as a window sent them.
    func requests() throws -> [WindowRequest] {
        try compactMap { frame in
            try WindowRequest.decode(frame)
        }
    }
}

/// A message as the frame it travels in, from the text of its JSON.
func controlFrame(_ json: String) -> WireFrame {
    WireFrame(.control, payload: Array(json.utf8))
}

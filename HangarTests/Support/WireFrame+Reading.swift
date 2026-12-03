//
//  WireFrame+Reading.swift
//  HangarTests
//

@testable import Hangar

// Frames as a test reads and makes them: what a list of frames says to the end that
// gets it, and a message as its frame from the text of its JSON.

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

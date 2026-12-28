//
//  RecordedProgram.swift
//  ZuttoEngine
//

#if DEBUG

/// A recorded screen (`PlayedScreen`), as a preview shows one: it echoes what is typed and never
/// does anything by itself.
final class RecordedProgram: PlayedProgram {
    var onChange: () -> Void = {}

    private var screen: PlayedScreen

    init(_ kind: PreviewScreen) {
        screen = PlayedScreen(kind)
    }

    func type(_ bytes: ArraySlice<UInt8>) {
        screen.type(bytes)
    }

    func drawn(cols: Int, rows: Int) -> [UInt8] {
        screen.drawn(cols: cols, rows: rows)
    }
}

#endif

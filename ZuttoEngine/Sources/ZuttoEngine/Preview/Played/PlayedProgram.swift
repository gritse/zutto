//
//  PlayedProgram.swift
//  ZuttoEngine
//

/// What runs in a played tab: it takes what is typed, and draws its whole screen in whatever
/// grid it is shown in.
protocol PlayedProgram: AnyObject {
    /// Called when it has something new to show that nobody typed.
    var onChange: () -> Void { get set }

    func type(_ bytes: ArraySlice<UInt8>)

    /// All it shows, from an empty screen.
    func drawn(cols: Int, rows: Int) -> [UInt8]
}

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

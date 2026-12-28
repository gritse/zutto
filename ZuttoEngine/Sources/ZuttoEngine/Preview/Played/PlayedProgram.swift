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

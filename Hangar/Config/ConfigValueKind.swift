//
//  ConfigValueKind.swift
//  Hangar
//

import Foundation

/// What a setting's value is: which values Hangar can use, and how the settings
/// reference at the end of the config describes them.
nonisolated enum ConfigValueKind: Equatable, Sendable {
    /// `true` or `false`, in any letter case.
    case bool

    /// One of a few words, in any letter case.
    case choice([String])

    /// A number no smaller than the minimum.
    case number(minimum: Int)

    /// A whole number no smaller than the minimum.
    case wholeNumber(minimum: Int)

    /// A colour, as `ConfigColor` reads it.
    case color

    /// One of the 16 ANSI colours, as `N=` and a colour.
    case paletteEntry

    /// Keys and what they do, as `keys=action` (see `Keybindings`).
    case keybind

    /// Ghostty's `mouse-scroll-multiplier` (see `ScrollMultiplier`).
    case scrollMultiplier

    /// Any text. The description says what it names.
    case text(String)

    /// The palette's entries: SwiftTerm's 16 ANSI colours.
    static let paletteIndices = 0...15

    /// Whether Hangar can use the value, which is not empty.
    func accepts(_ value: String) -> Bool {
        switch self {
        case .bool:
            ["true", "false"].contains(value.lowercased())

        case .choice(let words):
            words.contains(value.lowercased())

        case .number(let minimum):
            Double(value).map { $0.isFinite && $0 >= Double(minimum) } ?? false

        case .wholeNumber(let minimum):
            Int(value).map { $0 >= minimum } ?? false

        case .color:
            ConfigColor.hexDigits(value) != nil

        case .paletteEntry:
            Self.isPaletteEntry(value)

        case .keybind:
            Keybindings(lines: [value]).unreadable.isEmpty

        case .scrollMultiplier:
            ScrollMultiplier(value) != nil

        case .text:
            true
        }
    }

    /// The values it takes, in the words of the settings reference.
    var allowed: String {
        switch self {
        case .bool: "true | false"
        case .choice(let words): words.joined(separator: " | ")
        case .number(let minimum): "a number, \(minimum) or more"
        case .wholeNumber(let minimum): "a whole number, \(minimum) or more"
        case .color: Self.colorForms
        case .paletteEntry: "N=COLOR, N from \(Self.paletteIndices.lowerBound) to \(Self.paletteIndices.upperBound)"
        case .keybind: "keys=action, as cmd+shift+t=new_tab"
        case .scrollMultiplier: "a number, or precision:N,discrete:N"
        case .text(let description): description
        }
    }

    /// How a colour is written, in the reference's words.
    private static let colorForms = "#rgb, #rrggbb, #rrrgggbbb or #rrrrggggbbbb, the # optional"

    // MARK: Reading values

    private static func isPaletteEntry(_ value: String) -> Bool {
        let parts = value.split(separator: "=", maxSplits: 1)

        guard parts.count == 2, let index = Int(parts[0].trimmingCharacters(in: .whitespaces)) else {
            return false
        }

        return paletteIndices.contains(index) && ConfigColor.hexDigits(String(parts[1])) != nil
    }
}

//
//  ConfigValueKind.swift
//  Zutto
//

import Foundation

/// What a setting's value is: which values Zutto can use, and how the settings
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

    /// The names of programs, separated by commas (see `programNames(_:)`).
    case programNames

    /// Any text. The description says what it names.
    case text(String)

    /// The palette's entries: SwiftTerm's 16 ANSI colours.
    static let paletteIndices = 0...15

    /// Whether Zutto can use the value, which is not empty.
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
            Self.paletteEntry(value) != nil

        case .keybind:
            Keybindings(lines: [value]).unreadable.isEmpty

        case .scrollMultiplier:
            ScrollMultiplier(value) != nil

        case .programNames:
            Self.programNames(value) != nil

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
        case .programNames: "the names of programs, separated by commas, as lazygit, btop"
        case .text(let description): description
        }
    }

    /// How a colour is written, in the reference's words.
    private static let colorForms = "#rgb, #rrggbb, #rrrgggbbb or #rrrrggggbbbb, the # optional"

    // MARK: Reading values

    /// The entry a `palette` value is about and its colour, as `N=COLOR` says them, or
    /// `nil` when it says neither.
    static func paletteEntry(_ value: String) -> (index: Int, color: String)? {
        let parts = value.split(separator: "=", maxSplits: 1)

        guard parts.count == 2,
              let index = Int(parts[0].trimmingCharacters(in: .whitespaces)), paletteIndices.contains(index),
              let digits = ConfigColor.hexDigits(String(parts[1]))
        else {
            return nil
        }

        return (index, "#" + digits)
    }

    /// The most programs a value names, and the most bytes of a name: what an agent
    /// keeps of a list it is told (`CatalogLimits.restoredPrograms`, `programNameBytes`
    /// in the package, which this file, compiled into the tool too, cannot name; a test
    /// holds the two rules to each other).
    static let mostProgramNames = 32
    static let programNameBytes = 64

    /// The programs a value names, each once and in their order, or `nil` when a part
    /// between two commas is no name, or there are more than a list takes. The blanks
    /// around a name, a part with nothing in it and a name that was there before are
    /// passed over.
    static func programNames(_ value: String) -> [String]? {
        var names: [String] = []

        for part in value.split(separator: ",") {
            let name = part.trimmingCharacters(in: .whitespaces)

            guard !name.isEmpty, !names.contains(name) else {
                continue
            }

            guard isProgramName(name) else {
                return nil
            }

            names.append(name)
        }

        return names.count <= mostProgramNames ? names : nil
    }

    /// Whether a text names a program that can come back with its tab: the name of a
    /// file alone, without its folder, of ASCII letters, digits and `. _ + - @`, not
    /// beginning with `-`, neither `.` nor `..`, and not Claude Code's, which has a
    /// setting of its own.
    static func isProgramName(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= programNameBytes, !name.hasPrefix("-"), ![".", "..", claudeCode].contains(name) else {
            return false
        }

        return name.unicodeScalars.allSatisfy { programNameCharacters.contains($0) }
    }

    /// The name Claude Code is started by.
    static let claudeCode = "claude"

    private static let programNameCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._+-@".unicodeScalars)
}

//
//  ProgramEntry.swift
//  Zutto
//

import Foundation

/// What a text typed into the field that adds programs to the list gives: the names
/// it adds, or why it adds none. Several names can be typed, or pasted, at once, with
/// commas or blanks between them.
nonisolated struct ProgramEntry: Equatable, Sendable {
    /// Why a text adds nothing, in the order a text is checked: its parts first, each
    /// as it comes, then the list.
    nonisolated enum Problem: Equatable, Sendable {
        /// A part names a folder, or a program with its folder.
        case folder

        /// A part begins with `-`, which a shell reads as an option.
        case leadingDash

        /// A part has a character no name has.
        case characters

        /// A part is longer than a name may be.
        case tooLong

        /// Claude Code, which has a setting of its own.
        case claudeCode

        /// Every name is in the list already.
        case listedAlready

        /// The list would have more names than it takes.
        case tooMany

        /// What the field says under itself, in one line.
        var text: LocalizedStringResource {
            switch self {
            case .folder: "Type the name alone, without its folder."
            case .leadingDash: "A name cannot begin with a dash."
            case .characters: "Only letters, digits and . _ + - @"
            case .tooLong: "A name has \(ConfigValueKind.programNameBytes) characters at most."
            case .claudeCode: "Claude Code has its own setting, above."
            case .listedAlready: "Already in the list."
            case .tooMany: "The list takes \(ConfigValueKind.mostProgramNames) programs at most."
            }
        }
    }

    /// The names the text adds to the list, in the order typed, each once and none
    /// that is listed already. None while something is wrong.
    let names: [String]

    /// What is wrong with the text, or `nil`: also for a text with nothing in it, which
    /// adds nothing and needs no words.
    let problem: Problem?

    /// - Parameter listed: The names in the list now, which are told apart by their
    ///   letters as they are.
    init(text: String, listed: [String]) {
        let parts = text.split { $0 == "," || $0.isWhitespace }.map(String.init)

        if let problem = parts.lazy.compactMap(Self.problem).first {
            self.init(names: [], problem: problem)

            return
        }

        let names = Self.added(parts, to: listed)

        if names.isEmpty {
            self.init(names: [], problem: parts.isEmpty ? nil : .listedAlready)
        } else if listed.count + names.count > ConfigValueKind.mostProgramNames {
            self.init(names: [], problem: .tooMany)
        } else {
            self.init(names: names, problem: nil)
        }
    }

    private init(names: [String], problem: Problem?) {
        self.names = names
        self.problem = problem
    }

    /// Whether there is something to add.
    var canAdd: Bool {
        !names.isEmpty
    }

    /// The names of these that a list does not have yet, each once, in their order:
    /// what is added to it, so that it never has a name twice, whoever asks.
    static func added(_ names: [String], to listed: [String]) -> [String] {
        var added: [String] = []

        for name in names where !listed.contains(name) && !added.contains(name) {
            added.append(name)
        }

        return added
    }

    /// The list without one of its names, and the name that is selected in its place:
    /// the one that took its place, or else the last.
    static func list(_ names: [String], without name: String) -> (names: [String], selection: String?) {
        guard let index = names.firstIndex(of: name) else {
            return (names, nil)
        }

        var left = names

        left.remove(at: index)

        return (left, left.isEmpty ? nil : left[min(index, left.count - 1)])
    }

    /// What is wrong with one name, or `nil` for one the config takes
    /// (`ConfigValueKind.isProgramName`).
    private static func problem(with name: String) -> Problem? {
        if name.contains("/") || name == "." || name == ".." {
            return .folder
        }

        if name == ConfigValueKind.claudeCode {
            return .claudeCode
        }

        if name.hasPrefix("-") {
            return .leadingDash
        }

        // A name is ASCII, so its bytes are its characters.
        if name.utf8.count > ConfigValueKind.programNameBytes, name.allSatisfy(\.isASCII) {
            return .tooLong
        }

        return ConfigValueKind.isProgramName(name) ? nil : .characters
    }
}

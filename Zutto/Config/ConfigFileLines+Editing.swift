//
//  ConfigFileLines+Editing.swift
//  Zutto
//

import Foundation

// Changing settings in the config file in place. A line the change is not about keeps
// its bytes and its place among the others, and nothing in the reference is touched.

nonisolated extension ConfigFileLines {
    /// Makes the change, or nothing when what it writes could not be read again
    /// (`ConfigEdit.isValid`).
    mutating func apply(_ edit: ConfigEdit) {
        guard edit.isValid else {
            return
        }

        switch edit {
        case .set(let key, let value): set(key, to: value)
        case .reset(let key): lines.removeAll { $0.setting?.key == key }
        case .setFonts(let names): setFonts(names)
        case .setPaletteColor(let index, let color): setPaletteColor(index, to: color)
        case .setKeys(let stroke, let command): setKeys(stroke, of: command)
        }
    }

    /// Rewrites the last line of the key, the one that counts. Earlier ones did not count
    /// before and do not after: they stay, as they may be how a person lays out a base
    /// and what overrides it. Without a line of the key, one is added.
    private mutating func set(_ key: String, to value: String) {
        guard let last = lines.lastIndex(where: { $0.setting?.key == key }) else {
            add(key, value)

            return
        }

        let isColor = ConfigSetting.named(key)?.kind == .color

        if !isColor || !Config.isSameColor(lines[last].setting?.value, value) {
            rewrite(last, to: value)
        }
    }

    // MARK: Fonts

    private static let fonts = "font-family"

    /// Gives the font lines the names in order. Only the lines after the last empty one
    /// count, which starts the list anew: those before it stay.
    private mutating func setFonts(_ names: [String]) {
        guard !names.isEmpty else {
            lines.removeAll { $0.setting?.key == Self.fonts }

            return
        }

        // An empty line starts the list, and nothing is to follow it.
        if names == [""] {
            for index in countedFontLines.reversed() {
                lines.remove(at: index)
            }

            if !lines.contains(where: { $0.setting?.key == Self.fonts }) {
                addBesideOthers(Self.fonts, "")
            }

            return
        }

        // With fewer names than lines, the lines of the fonts that were taken away go,
        // so that the others stay as they are.
        for index in countedFontLines.reversed() where countedFontLines.count > names.count {
            if let name = lines[index].setting?.value, !names.contains(name) {
                lines.remove(at: index)
            }
        }

        let counted = countedFontLines

        for (index, name) in zip(counted, names) {
            rewrite(index, to: name)
        }

        for index in counted.dropFirst(names.count).reversed() {
            lines.remove(at: index)
        }

        for name in names.dropFirst(counted.count) {
            addBesideOthers(Self.fonts, name)
        }
    }

    /// Where the font lines that count are.
    private var countedFontLines: [Int] {
        let all = lines.indices.filter { lines[$0].setting?.key == Self.fonts }
        let start = all.lastIndex { lines[$0].setting?.value.isEmpty == true }.map { $0 + 1 } ?? 0

        return Array(all[start...])
    }

    // MARK: The palette

    private static let palette = "palette"

    /// Rewrites the last line of the entry, or adds one after the palette's other lines.
    /// `nil` takes out every line of the entry. A palette line that cannot be read is no
    /// entry's, and stays.
    private mutating func setPaletteColor(_ index: Int, to color: String?) {
        func isOfTheEntry(_ line: Line) -> Bool {
            guard let setting = line.setting, setting.key == Self.palette else {
                return false
            }

            return ConfigValueKind.paletteEntry(setting.value)?.index == index
        }

        guard let color else {
            lines.removeAll(where: isOfTheEntry)

            return
        }

        guard let last = lines.lastIndex(where: isOfTheEntry) else {
            addBesideOthers(Self.palette, "\(index)=\(color)")

            return
        }

        let given = lines[last].setting.flatMap { ConfigValueKind.paletteEntry($0.value)?.color }

        if !Config.isSameColor(given, color) {
            rewrite(last, to: "\(index)=\(color)")
        }
    }

    // MARK: Lines

    /// Gives a line another value, and leaves it as it is when it has that already.
    mutating func rewrite(_ index: Int, to value: String) {
        guard lines[index].setting?.value != value, let line = lines[index].giving(value) else {
            return
        }

        lines[index] = line
    }

    /// Adds a line after the last one of the same key, or where a new setting goes.
    mutating func addBesideOthers(_ key: String, _ value: String) {
        guard let last = lines.lastIndex(where: { $0.setting?.key == key }) else {
            add(key, value)

            return
        }

        if let line = Line(setting: key, to: value) {
            insert(line, after: last)
        }
    }

    /// Adds a line for a key the file does not have: after the last line that sets
    /// something; else after the last one that is not blank, a comment as a rule, and the
    /// blank line after that, which is added where there is none; else first. A reference that would follow at once gets a
    /// blank line before it.
    private mutating func add(_ key: String, _ value: String) {
        guard let line = Line(setting: key, to: value) else {
            return
        }

        var place = lines.lastIndex { $0.setting != nil }

        if place == nil, let comment = lines.lastIndex(where: { !$0.isBlank }) {
            if comment == lines.count - 1 {
                insert(.blank, after: comment)
            }

            place = comment + 1
        }

        insert(line, after: place)

        let added = place.map { $0 + 1 } ?? 0

        if !reference.isEmpty, added == lines.count - 1 {
            insert(.blank, after: added)
        }
    }

    /// Puts a line after another, or first with `nil`, and ends it as the file's lines
    /// end. In a file that mixes a lone `\r` with `\n`, a blank line after one that ends in
    /// `\r` can become one end with it: the bytes are the same, and no setting is lost. The line before it gets an end if it has none, as the file's last one may.
    private mutating func insert(_ line: Line, after index: Int?) {
        if let index, lines[index].end.isEmpty {
            lines[index].end = lineEnd
        }

        lines.insert(Line(content: line.content, end: lineEnd), at: index.map { $0 + 1 } ?? 0)
    }
}

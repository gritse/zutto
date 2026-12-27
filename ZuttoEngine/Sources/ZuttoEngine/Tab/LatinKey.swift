//
//  LatinKey.swift
//  ZuttoEngine
//

/// The key of a Latin keyboard that is where a letter is on a Cyrillic one. `ctrl` and `option` are about a key and
/// not about its letter: `ctrl` with "с" is `ctrl` with "c", as on a computer, whose keyboard says which key it was.
/// The phone's says the letter alone, and there is no control character for a Cyrillic one.
package nonisolated enum LatinKey {
    /// Russian, and what Ukrainian and Belarusian have in other places.
    private static let keys: [Character: Character] = {
        let rows = [
            ("йцукенгшщзхъ", "qwertyuiop[]"),
            ("фывапролджэ", "asdfghjkl;'"),
            ("ячсмитьбю", "zxcvbnm,."),
            ("ёіїєґў", "`s]'\\o"),
        ]

        var keys: [Character: Character] = [:]

        for (letters, latin) in rows {
            for (letter, key) in zip(letters, latin) {
                keys[letter] = key
            }
        }

        return keys
    }()

    /// The key for what was typed, or `nil` for anything but one Cyrillic letter. A capital is its key too: the
    /// keyboard begins a line with one by itself.
    package static func of(_ typed: String) -> String? {
        guard typed.count == 1, let letter = typed.lowercased().first else {
            return nil
        }

        return keys[letter].map { String($0) }
    }
}

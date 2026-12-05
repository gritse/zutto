//
//  String+Wrapped.swift
//  Hangar
//

nonisolated extension String {
    /// The text as lines of at most `width` characters, broken between words, for
    /// where nothing breaks lines for us: a terminal breaks a line that is too long
    /// wherever it ends, in the middle of a word.
    ///
    /// A word that is longer than a line is cut where the line ends: there is nowhere
    /// better. A width that is no width, as that of a view without a size, gives the
    /// text as one line.
    func wrapped(toWidth width: Int) -> [String] {
        guard width > 0 else {
            return [self]
        }

        var lines: [String] = []
        var line = ""

        for word in split(separator: " ", omittingEmptySubsequences: true) {
            var word = String(word)

            if !line.isEmpty, line.count + 1 + word.count <= width {
                line += " " + word

                continue
            }

            if !line.isEmpty {
                lines.append(line)
                line = ""
            }

            while word.count > width {
                lines.append(String(word.prefix(width)))
                word = String(word.dropFirst(width))
            }

            line = word
        }

        if !line.isEmpty || lines.isEmpty {
            lines.append(line)
        }

        return lines
    }
}

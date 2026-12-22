//
//  ConfigFileLines+Keys.swift
//  Zutto
//

// Putting a command on other keys. The keys start from Zutto's defaults, which no line
// says, and each `keybind` line changes what is so far, so what is to be written follows
// from what the lines that stay come to.

nonisolated extension ConfigFileLines {
    private static let keys = "keybind"

    /// Has one line at most say the keys: the command's own line, or the one that was on
    /// the new keys, is rewritten where it stands, and the others of the two go. No line
    /// is left when what stays comes to what is wanted by itself, as the command's default
    /// keys do. Without new keys, those the command would still have are unbound. Lines
    /// that do something else on other keys, and those Zutto cannot read, stay.
    ///
    /// Where the line stands does not matter: nothing that stays is about the command or
    /// its new keys.
    mutating func setKeys(_ stroke: KeyStroke?, of command: AppCommand) {
        guard Keybindings(lines: keyLines(but: []))[command] != stroke else {
            return
        }

        let ofTheCommand = lines.indices.filter { binding(at: $0)?.action == .command(command) }
        let onTheKeys = lines.indices.filter { stroke != nil && binding(at: $0)?.stroke == stroke }
        let replaced = Set(ofTheCommand + onTheKeys)
        let left = Keybindings(lines: keyLines(but: replaced))[command]

        let value: String? = if left == stroke {
            nil
        } else if let stroke {
            "\(stroke.configTrigger)=\(command.configName)"
        } else {
            left.map { "\($0.configTrigger)=unbind" }
        }

        let kept = value == nil ? nil : ofTheCommand.last ?? onTheKeys.last

        if let value, let kept {
            rewrite(kept, to: value)
        } else if let value {
            addBesideOthers(Self.keys, value)
        }

        for index in replaced.sorted(by: >) where index != kept {
            lines.remove(at: index)
        }
    }

    /// What a line of the file puts on which keys, or `nil` for any other line.
    private func binding(at index: Int) -> (stroke: KeyStroke, action: KeyAction)? {
        guard let setting = lines[index].setting, setting.key == Self.keys else {
            return nil
        }

        return Keybindings.binding(of: setting.value)
    }

    /// The values of the `keybind` lines, but for some lines of the file.
    private func keyLines(but left: Set<Int>) -> [String] {
        lines.indices
            .filter { !left.contains($0) }
            .compactMap { lines[$0].setting }
            .filter { $0.key == Self.keys }
            .map(\.value)
    }
}

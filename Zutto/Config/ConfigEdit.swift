//
//  ConfigEdit.swift
//  Zutto
//

/// One change of a setting in the config file, as the settings window makes it.
nonisolated enum ConfigEdit: Equatable, Sendable {
    /// Gives a setting that is given once a value.
    case set(key: String, value: String)

    /// Takes a setting out of the file, so that the theme's value or the default counts.
    case reset(key: String)

    /// Makes these the config's fonts, in order. None is as taking them out, and one empty
    /// name is none, a theme's neither.
    case setFonts([String])

    /// Gives one of the 16 colours a value, or takes it out with `nil`.
    case setPaletteColor(index: Int, color: String?)

    /// Puts a command on these keys, which are taken from what has them, or takes its keys
    /// away with `nil`.
    case setKeys(KeyStroke?, of: AppCommand)

    /// Whether Zutto could read what the change writes. One it could not is never
    /// written: a value its setting does not take, and one that would break its line.
    var isValid: Bool {
        switch self {
        case .set(let key, let value):
            guard let setting = ConfigSetting.named(key), !setting.repeats else {
                return false
            }

            return !value.isEmpty && Self.fitsALine(value) && setting.accepts(value)

        // The keys are never taken out all at once: among their lines are those that type
        // text, and those Zutto cannot read, which nothing in the window shows how to
        // write again.
        case .reset(let key):
            return ConfigSetting.named(key) != nil && key != "keybind"

        case .setFonts(let names):
            return names == [""] || names.allSatisfy { !$0.isEmpty && Self.fitsALine($0) }

        case .setPaletteColor(let index, let color):
            return ConfigValueKind.paletteIndices.contains(index) && color.map { ConfigColor.hexDigits($0) != nil } ?? true

        case .setKeys(let stroke, _):
            return stroke.map(Self.canBind) ?? true
        }
    }

    /// Whether a command can be on the keys: a line can say them, and they are more than
    /// typing.
    static func canBind(_ stroke: KeyStroke) -> Bool {
        stroke.hasCommandModifier && KeyStroke(trigger: stroke.configTrigger) == stroke && fitsALine(stroke.configTrigger)
    }

    /// Whether it changes what the other changes, so that the later one of the two is
    /// enough.
    func isAboutTheSame(as other: ConfigEdit) -> Bool {
        switch (self, other) {
        case (.set(let key, _), .set(let otherKey, _)), (.set(let key, _), .reset(let otherKey)),
             (.reset(let key), .set(let otherKey, _)), (.reset(let key), .reset(let otherKey)): key == otherKey
        case (.setPaletteColor(let index, _), .setPaletteColor(let otherIndex, _)): index == otherIndex
        default: false
        }
    }

    /// Whether the text can be written in one line: nothing in it ends a line, and
    /// nothing is a control character, and it reads back as it is.
    private static func fitsALine(_ text: String) -> Bool {
        !text.contains(where: \.isNewline)
            && !text.unicodeScalars.contains { $0.properties.generalCategory == .control }
            && ConfigFileLines.Line.canGive(text)
    }
}

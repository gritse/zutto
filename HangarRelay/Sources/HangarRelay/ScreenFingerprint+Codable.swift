//
//  ScreenFingerprint+Codable.swift
//  Hangar
//

// A fingerprint in a message. Its numbers are written as 16 hexadecimal digits each, and
// not as JSON numbers: not every reader of JSON holds 64 bits in a number.

nonisolated extension ScreenFingerprint: Codable {
    private enum CodingKeys: String, CodingKey {
        case screen
        case alternateScreen = "alternate_screen"
        case cursor, modes, colors
    }

    /// How many hexadecimal digits a number is written with.
    private static let digits = 16

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        screen = try Self.number(.screen, in: container)
        cursor = try Self.number(.cursor, in: container)
        modes = try Self.number(.modes, in: container)
        colors = try Self.number(.colors, in: container)

        if container.contains(.alternateScreen) {
            alternateScreen = try Self.number(.alternateScreen, in: container)
        } else {
            alternateScreen = nil
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(Self.text(screen), forKey: .screen)
        try container.encodeIfPresent(alternateScreen.map(Self.text), forKey: .alternateScreen)
        try container.encode(Self.text(cursor), forKey: .cursor)
        try container.encode(Self.text(modes), forKey: .modes)
        try container.encode(Self.text(colors), forKey: .colors)
    }

    private static func text(_ number: UInt64) -> String {
        let text = String(number, radix: 16)

        return String(repeating: "0", count: digits - text.count) + text
    }

    private static func number(
        _ key: CodingKeys,
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws -> UInt64 {
        let text = try container.decode(String.self, forKey: key)

        guard text.utf8.count == digits, text.allSatisfy(\.isHexDigit), let number = UInt64(text, radix: 16) else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "A fingerprint's number is 16 hexadecimal digits, and not \(text)"
            )
        }

        return number
    }
}

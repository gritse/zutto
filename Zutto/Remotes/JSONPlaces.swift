//
//  JSONPlaces.swift
//  Zutto
//

/// Where the fields of an object and the items of a list are among the bytes of a JSON
/// text. It looks one level deep, decodes nothing, and is meant for a text Foundation
/// has read: what it does not understand is a `Failure`.
nonisolated struct JSONPlaces {
    /// A field of an object: its key with the quotes, and its value.
    nonisolated struct Field: Equatable {
        let key: Range<Int>
        let value: Range<Int>
    }

    /// Why the places cannot be told.
    nonisolated enum Failure: Error, Equatable {
        /// A comma follows the last field or item, which Foundation reads past.
        case commaAfterTheLast

        case notUnderstood
    }

    let bytes: [UInt8]

    /// The mark some editors put at the start of a file in UTF-8. The decoder reads past it.
    static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// The bytes that are blanks to JSON.
    static let blanks: Set<UInt8> = [UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\n"), UInt8(ascii: "\r")]

    /// Where the text begins: after a byte order mark.
    var start: Int {
        bytes.starts(with: Self.byteOrderMark) ? Self.byteOrderMark.count : 0
    }

    /// Whether there is nothing but blanks.
    var isBlank: Bool {
        pastBlanks(from: start) == bytes.count
    }

    /// The first place from `start` on that is no blank.
    func pastBlanks(from start: Int) -> Int {
        var place = start

        while place < bytes.count, Self.blanks.contains(bytes[place]) {
            place += 1
        }

        return place
    }

    /// The fields of the object that begins at a place, in their order.
    func fields(ofObjectAt start: Int) throws(Failure) -> [Field] {
        var fields: [Field] = []

        try parts(at: start, from: "{", to: "}") { place in
            guard let key = string(at: place) else {
                return nil
            }

            let colon = pastBlanks(from: key.upperBound)

            guard byte(at: colon) == UInt8(ascii: ":"), let value = value(at: pastBlanks(from: colon + 1)) else {
                return nil
            }

            fields.append(Field(key: key, value: value))

            return value.upperBound
        }

        return fields
    }

    /// The items of the list that begins at a place, in their order.
    func items(ofListAt start: Int) throws(Failure) -> [Range<Int>] {
        var items: [Range<Int>] = []

        try parts(at: start, from: "[", to: "]") { place in
            guard let item = value(at: place) else {
                return nil
            }

            items.append(item)

            return item.upperBound
        }

        return items
    }

    // MARK: What it is made of

    private func byte(at place: Int) -> UInt8? {
        bytes.indices.contains(place) ? bytes[place] : nil
    }

    /// Goes through what is between two brackets and separated by commas.
    ///
    /// - Parameter part: Reads the part at a place and says where it ends, or `nil`.
    private func parts(at start: Int, from open: Unicode.Scalar, to close: Unicode.Scalar, _ part: (Int) -> Int?) throws(Failure) {
        guard byte(at: start) == UInt8(ascii: open) else {
            throw .notUnderstood
        }

        var place = pastBlanks(from: start + 1)

        if byte(at: place) == UInt8(ascii: close) {
            return
        }

        while let end = part(place) {
            place = pastBlanks(from: end)

            guard byte(at: place) == UInt8(ascii: ",") else {
                guard byte(at: place) == UInt8(ascii: close) else {
                    throw .notUnderstood
                }

                return
            }

            place = pastBlanks(from: place + 1)

            guard byte(at: place) != UInt8(ascii: close) else {
                throw .commaAfterTheLast
            }
        }

        throw .notUnderstood
    }

    /// The string that begins at a place, with its quotes.
    private func string(at start: Int) -> Range<Int>? {
        guard byte(at: start) == UInt8(ascii: "\"") else {
            return nil
        }

        var place = start + 1

        while let byte = byte(at: place) {
            switch byte {
            case UInt8(ascii: "\""): return start..<place + 1
            case UInt8(ascii: "\\"): place += 2
            default: place += 1
            }
        }

        return nil
    }

    /// The value that begins at a place. Of an object and a list only the brackets are
    /// counted, outside the strings in them.
    private func value(at start: Int) -> Range<Int>? {
        var depth = 0
        var place = start

        while let byte = byte(at: place) {
            switch byte {
            case UInt8(ascii: "\""):
                guard let string = string(at: place) else {
                    return nil
                }

                place = string.upperBound

            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1
                place += 1

            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                guard depth > 0 else {
                    return start == place ? nil : start..<place
                }

                depth -= 1
                place += 1

            case UInt8(ascii: ",") where depth == 0:
                return start == place ? nil : start..<place

            default:
                guard depth > 0 || !Self.blanks.contains(byte) else {
                    return start..<place
                }

                place += 1

                continue
            }

            if depth == 0 {
                return start..<place
            }
        }

        return nil
    }
}

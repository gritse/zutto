//
//  DaemonLine+Nesting.swift
//  Zutto
//

// How deep a line's JSON is nested, looked at before it is read: Foundation's
// reading recurses for each level, and a line of a megabyte can be nested that deep,
// which runs out of the stack long before Foundation's own limit on a thread of
// 128 KiB, as Linux's C library gives one (a Linux agent ended at 300 levels). No
// message of the protocols nests deeper than a few levels, a split's layout of the
// most panes included, so a line nested deeper than `deepest` is not read.

public nonisolated extension DaemonLine {
    /// The most levels of objects and arrays a line is read with.
    static let deepest = 32

    /// Whether a line's objects and arrays are nested deeper than `deepest`, counted
    /// outside its strings.
    static func isNestedTooDeep(_ line: [UInt8]) -> Bool {
        var depth = 0
        var inString = false
        var escaped = false

        for byte in line {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }

                continue
            }

            switch byte {
            case UInt8(ascii: "\""):
                inString = true

            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1

                if depth > deepest {
                    return true
                }

            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                depth -= 1

            default:
                break
            }
        }

        return false
    }
}

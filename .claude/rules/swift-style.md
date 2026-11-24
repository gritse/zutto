# Swift code style

## Blank lines between steps

Separate the logical steps of a function body with blank lines: guard clauses, declarations, loops, the lines that act on a value, and the final `return`. Code packed together without blank lines is hard to scan.

Put the body of a `guard … else` on its own lines, never on one line.

```swift
// Avoid
private static func read(_ file: URL) -> [String: [String]] {
    guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
    var values: [String: [String]] = [:]
    for line in text.split(whereSeparator: \.isNewline) {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else { continue }
        let key = line[..<separator].trimmingCharacters(in: .whitespaces)
        let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
        values[key, default: []].append(value)
    }
    return values
}
```

```swift
// Prefer
private static func read(_ file: URL) -> [String: [String]] {
    guard let text = try? String(contentsOf: file, encoding: .utf8) else {
        return [:]
    }

    var values: [String: [String]] = [:]

    for line in text.split(whereSeparator: \.isNewline) {
        let line = line.trimmingCharacters(in: .whitespaces)

        guard !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
            continue
        }

        let key = line[..<separator].trimmingCharacters(in: .whitespaces)
        let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)

        values[key, default: []].append(value)
    }

    return values
}
```

Prefer plain `guard`/`if` steps over long chained `flatMap`/`map` one-liners when the chain packs several steps into one line.

A run of closely related one-line declarations, such as a block of one-line computed properties, may stay grouped without blank lines.

## Named constants over commented literals

When the SDK provides a named constant, import it and use it. Do not write the raw value with a comment naming the constant.

```swift
// Avoid
let left: UInt = 0x20  // NX_DEVICELALTKEYMASK

// Prefer
import IOKit.hidsystem

let left = UInt(NX_DEVICELALTKEYMASK)
```

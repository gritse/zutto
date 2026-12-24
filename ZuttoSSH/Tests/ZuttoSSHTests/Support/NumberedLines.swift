//
//  NumberedLines.swift
//  Zutto
//

/// Checks output that is the numbers from 0 up, each as nine digits and a line end,
/// while it comes in chunks cut anywhere.
struct NumberedLines {
    private(set) var count = 0
    private(set) var isInOrder = true

    private var line: [UInt8] = []
    private var next = 0

    mutating func take(_ chunk: [UInt8]) {
        count += chunk.count

        for byte in chunk {
            guard byte == UInt8(ascii: "\n") else {
                line.append(byte)

                continue
            }

            if line.count != 9 || Int(String(decoding: line, as: UTF8.self)) != next {
                isInOrder = false
            }

            line.removeAll(keepingCapacity: true)
            next += 1
        }
    }
}

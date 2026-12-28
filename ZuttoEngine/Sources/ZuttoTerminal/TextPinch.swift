//
//  TextPinch.swift
//  ZuttoTerminal
//

#if os(iOS)

/// A pinch over a terminal, which makes its text larger or smaller in whole points. The size the text
/// has while it lasts is only drawn; the terminal takes the last one when the fingers are lifted.
///
/// Two fingers that scroll drift a little apart or together. So nothing changes until they went a tenth of
/// their distance, and from there it is counted.
nonisolated struct TextPinch: Equatable {
    /// The size the text had before.
    let base: Int

    /// The size it has now.
    private(set) var size: Int

    private let sizes: ClosedRange<Int>

    /// How far the fingers may drift, as the scale of their distance.
    private static let drift = 0.9...1.1

    /// The end of the drift at which the fingers left it, which the text's size counts from.
    private var start: Double?

    /// Whether the fingers went further apart or together than ones that scroll.
    var isMeant: Bool {
        start != nil
    }

    init(from size: Int, within sizes: ClosedRange<Int>) {
        base = size
        self.size = size
        self.sizes = sizes
    }

    /// The fingers are this many times as far apart as they were.
    ///
    /// - Returns: Whether the text has another size now.
    mutating func move(to scale: Double) -> Bool {
        if start == nil, !Self.drift.contains(scale) {
            start = scale > 1 ? Self.drift.upperBound : Self.drift.lowerBound
        }

        guard let start else {
            return false
        }

        let wanted = (Double(base) * scale / start).rounded()
        let next = Int(min(max(wanted, Double(sizes.lowerBound)), Double(sizes.upperBound)))

        guard next != size else {
            return false
        }

        size = next

        return true
    }

    /// How much larger the terminal is drawn meanwhile.
    var drawnScale: Double {
        Double(size) / Double(base)
    }
}

#endif

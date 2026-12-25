//
//  TabCounts.swift
//  ZuttoEngine
//

/// How many tabs there are in something, and how many of them show which signal: for a headline, a badge, or a
/// closed folder's line.
public nonisolated struct TabCounts: Hashable, Sendable {
    public let tabs: Int

    private let signals: [TabSignal: Int]

    /// How many of the tabs show this signal. A tab whose program reports nothing shows none, and is counted in
    /// `tabs` alone.
    public subscript(_ signal: TabSignal) -> Int {
        signals[signal] ?? 0
    }

    public init(tabs: Int, _ counts: [TabSignal: Int] = [:]) {
        self.tabs = tabs
        signals = counts.filter { $0.value != 0 }
    }

    /// The tabs with these signals, `nil` for one whose program reports nothing.
    init(of signals: some Sequence<TabSignal?>) {
        var tabs = 0
        var counts: [TabSignal: Int] = [:]

        for signal in signals {
            tabs += 1

            if let signal {
                counts[signal, default: 0] += 1
            }
        }

        self.init(tabs: tabs, counts)
    }

    static func + (one: TabCounts, other: TabCounts) -> TabCounts {
        TabCounts(tabs: one.tabs + other.tabs, one.signals.merging(other.signals, uniquingKeysWith: +))
    }
}

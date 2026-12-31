//
//  TabState+Surfaces.swift
//  ZuttoEngine
//

internal import ZuttoClient

// Which tab is open, by the surfaces in sight.

nonisolated extension TabState {
    /// The tab of the surface that came into sight last is the open one. While none
    /// is in sight the open tab stays for a turn, as a surface that is pushed over
    /// another comes into sight right after the one below went.
    mutating func settle() -> [TabEffect] {
        guard let last = surfaces.last else {
            return open == nil ? [] : [.putAwaySoon]
        }

        if let open, open.id == last.tab {
            return open.hasPicture ? [.move(toSurface: last.id)] : []
        }

        let effects = putAway()

        open = OpenTab(last.tab)

        return effects
    }

    /// Whether the open tab is on the screen: in a surface that its screen does not hide.
    var isOnTheScreen: Bool {
        surfaces.contains { $0.tab == open?.id && !$0.isHidden }
    }

    /// The open tab is no longer open: it lets go of its session, and its picture
    /// goes. What is in doubt of it stays, for when it is shown again.
    mutating func putAway() -> [TabEffect] {
        guard let was = open else {
            return []
        }

        var effects = tell(TabFacts()) { $0.putAway() }

        if was.hasPicture {
            effects.append(.dropPicture)
        }

        open = nil

        return effects
    }
}

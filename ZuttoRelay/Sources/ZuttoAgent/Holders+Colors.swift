//
//  Holders+Colors.swift
//  Zutto Agent
//

import ZuttoRelay

// The colors of the Zutto on this Mac, which every watch tells its holder: when it
// starts, and at every tell (`restyle`), so that a session no window shows answers
// with the colors in effect. The holder takes them only while no window is there, and
// only when they are other ones; it keeps them while a window is there, and takes them
// once that is gone (`SessionServer+WatcherColors.swift`).

extension Holders {
    /// Has every watched holder told these colors, and every holder watched later.
    func restyle(with colors: WindowColors) {
        self.colors = colors

        for watch in statusWatches.values {
            watch.restyle(with: colors)
        }
    }
}

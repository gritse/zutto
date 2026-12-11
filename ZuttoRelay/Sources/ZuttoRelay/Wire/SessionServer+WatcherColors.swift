//
//  SessionServer+WatcherColors.swift
//  Zutto
//

// The colors a watcher tells (`WireFeature.watch`). Zutto Agent restyles with the
// colors of the Zutto on its Mac, so that a session nobody shows answers with the
// colors in effect, which may have changed since a window last told them.
//
// The window is the authority: a watcher's colors are taken only while none is
// there, and only when they are other ones, as with a window's `if_changed`, so that
// what a program set stays and nobody is told of a change that is none. While a
// window is there they are kept, the last ones, and taken once the window is gone
// with none in its place: a window that showed the session without a view, or
// another Zutto's, in other colors, leaves it in the colors in effect.

extension SessionServer {
    /// Keeps a watcher's colors, and takes them while no window is there.
    func restyle(_ colors: WindowColors, fromWatcher number: Int) {
        watcherColors = colors

        guard connection == nil else {
            log.notice("A watcher's colors were kept for later: a window is there, whose colors count")

            return
        }

        session.restyle(colors, ifChanged: true)
    }

    /// Takes the colors a watcher told last, now that no window is there.
    func takeWatcherColors() {
        if let watcherColors {
            session.restyle(watcherColors, ifChanged: true)
        }
    }
}

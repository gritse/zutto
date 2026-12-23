//
//  WireFeature.swift
//  Zutto
//

/// What a side of the session protocol can do beyond its version, by the names it
/// lists in its `hello`. A feature is used only when both sides name it.
public nonisolated enum WireFeature {
    /// How this build paints, and what it makes a paint's fingerprint of
    /// (`RelayPainter`, `ScreenFingerprint`). Two builds on the same SwiftTerm can
    /// differ in that, because the code is Zutto's own. A build that changes what
    /// either produces raises the number, and a paint between two builds that name
    /// different ones is read all the same, and not compared.
    static let paint = "paint-2"

    /// The session chooses what its shell is started with where the window's `start`
    /// leaves it out: the shell, its environment, its name and the folder
    /// (`HostShell`). A window on another machine cannot know them. A session that
    /// does not name this needs all four, and reads a `start` without them as one it
    /// cannot read: so a window that leaves one out looks for the name first.
    public static let hostShell = "host-shell-1"

    /// The session takes a connection that says it in its `hello` as a watcher, not
    /// as a window: it replaces no window, and is told only what the program in the
    /// session reported of itself (`program_status`), the title, and the shell's end
    /// (`exited`, `failed_to_start`), first as they are and then each change. What a
    /// watcher sends but `close` and `restyle` is ignored. A watcher's `restyle` is
    /// taken only while no window is there, and only when the colors are other ones,
    /// as a window's `if_changed`: the window's colors count. While a window is there
    /// they are kept, and taken once it is gone. A session from before that ignored it
    /// as anything else a watcher sent, so it raises no feature: a watcher sends it to
    /// any session that watches. Zutto Agent watches the holders of its catalog so,
    /// and restyles them with its Zutto's colors. A session that names it replaces its
    /// window only when another window says `hello`; one before it did so when another
    /// connected, and is never dialled to be watched (`HolderProcess.isWatchable`).
    public static let watch = "watch-1"
}

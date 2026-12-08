//
//  WireFeature.swift
//  Hangar
//

/// What a side of the session protocol can do beyond its version, by the names it
/// lists in its `hello`. A feature is used only when both sides name it.
public nonisolated enum WireFeature {
    /// How this build paints, and what it makes a paint's fingerprint of
    /// (`RelayPainter`, `ScreenFingerprint`). Two builds on the same SwiftTerm can
    /// differ in that, because the code is Hangar's own. A build that changes what
    /// either produces raises the number, and a paint between two builds that name
    /// different ones is read all the same, and not compared.
    static let paint = "paint-1"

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
    /// watcher sends but `close` is ignored. Hangar Agent watches the holders of its
    /// catalog so. A session that names it replaces its window only when another
    /// window says `hello`; one before it did so when another connected, and is
    /// never dialled to be watched (`HolderProcess.isWatchable`).
    public static let watch = "watch-1"
}

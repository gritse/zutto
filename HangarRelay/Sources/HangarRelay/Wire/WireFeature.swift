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
}

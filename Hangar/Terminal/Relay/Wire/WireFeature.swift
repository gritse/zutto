//
//  WireFeature.swift
//  Hangar
//

/// What a side of the session protocol can do beyond its version, by the names it
/// lists in its `hello`. A feature is used only when both sides name it.
nonisolated enum WireFeature {
    /// How this build paints, and what it makes a paint's fingerprint of
    /// (`RelayPainter`, `ScreenFingerprint`). Two builds on the same SwiftTerm can
    /// differ in that, because the code is Hangar's own. A build that changes what
    /// either produces raises the number, and a paint between two builds that name
    /// different ones is read all the same, and not compared.
    static let paint = "paint-1"
}

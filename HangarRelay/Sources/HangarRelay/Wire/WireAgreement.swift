//
//  WireAgreement.swift
//  Hangar
//

/// What the two sides of a connection have in common, going by the `hello` of each.
/// Each side works it out once, when it has the other's `hello`
/// (`WireHello.agreement(with:)`), and reads it from then on: nothing else compares
/// versions, features or emulators.
public nonisolated struct WireAgreement: Equatable, Sendable {
    /// The version of the protocol that is spoken: the newest both have.
    public let version: Int

    /// The features both sides name.
    let features: Set<String>

    /// Whether both read the output with the same terminal emulator, and say so.
    let sameEmulator: Bool

    /// Whether a paint's fingerprint means the same on both sides: they are made by
    /// the same emulator, and by the same revision of the paint.
    var comparesPaints: Bool {
        sameEmulator && features.contains(WireFeature.paint)
    }

    /// Whether the window is a watcher (`WireFeature.watch`).
    public var watches: Bool {
        features.contains(WireFeature.watch)
    }
}

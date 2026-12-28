//
//  WireHello.swift
//  Zutto
//

/// What each side of the session protocol says of itself in its first frame, before
/// anything else and without waiting for the other's.
///
/// A session outlives the app, and so an update of it: an app meets sessions of
/// another version, and the two have to find out what both speak.
///
/// Frozen, with the frame header and `CLOSE`: every version of the protocol sends
/// `hello` as its first frame, each way, as a message with `version` and
/// `min_version`. Only so can two sides that have nothing else in common find that
/// out. An app that cannot speak to a session can still end it, with SIGTERM to the
/// process at the other end of the socket.
public nonisolated struct WireHello: Codable, Equatable, Sendable {
    /// The newest version of the protocol this side speaks.
    public var version: Int

    /// The oldest version it still speaks.
    public var minVersion: Int

    /// What it can do beyond its version, by name. A feature is used only when both
    /// sides name it, and nothing fails over one that only one side has. A `hello`
    /// that lists none need not say so.
    public var features: [String]

    /// The terminal emulator it reads the output with (`EmulatorIdentity`). What is
    /// only comparable between equal emulators, as a paint's fingerprint, is compared
    /// only when both say the same. Empty for a peer that does not say: it is then
    /// equal to no emulator.
    public var emulator: String

    /// Which Zutto a window belongs to: the same for every window of one app while it
    /// runs, and another for the next run. A session says it to its watchers, so that
    /// a Zutto can tell its own window from another's (`SessionEvent.window`). Absent
    /// from a session's and a watcher's `hello`, and from an older window's. An empty
    /// one, or one longer than `zuttoBytes`, counts as none (`namedZutto`).
    public var zutto: String?

    /// Whether the window takes the session only from nobody, or from a window of its
    /// own Zutto: a session whose window is another Zutto's, or one that named none,
    /// refuses it as replaced (`WireClose.replaced`), and its window stays. Every
    /// attach a window makes by itself says so; only the person's Take Back does not.
    /// A session before this does not know it, and takes the window as before.
    public var keepsOthers: Bool?

    /// How many bytes of pictures the window takes at most with a paint, as they are
    /// sent: compressed, in base64 and with their escape sequences. The pictures a
    /// program sent earlier are not in the paint itself; a session sends them after
    /// it, those on the screen first, as far as this goes, and never more than
    /// `mostPictureBytes` (`takenPictureBytes`). Absent, 0 or less means none, so that
    /// a window from before this gets the paint it always got. An older session does
    /// not know it, and sends none.
    ///
    /// A window that says a number accepts, for good: commands of the kitty graphics
    /// protocol that store, place and delete pictures, with pixels as `f=32`, compressed
    /// (`o=z`) or not, and placements for placeholder cells (`U=1`), all with `q=2`. They
    /// come among the shell's output, as such (`RelayOutput.shellPrinted`), and the window
    /// gives credit for them as for everything the shell printed: without that credit no
    /// more of them come.
    public var pictureBytes: Int?

    /// The longest `zutto` a session takes.
    public static let zuttoBytes = 96

    /// The most bytes of pictures a session sends with a paint: 8 MiB.
    public static let mostPictureBytes = 8 << 20

    private enum CodingKeys: String, CodingKey {
        case version
        case minVersion = "min_version"
        case features, emulator, zutto
        case keepsOthers = "keep_others"
        case pictureBytes = "picture_bytes"
    }

    init(version: Int, minVersion: Int, features: [String], emulator: String) {
        self.version = version
        self.minVersion = minVersion
        self.features = features
        self.emulator = emulator
    }

    /// Only the two versions have to be there: they are what the two sides agree by.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        version = try container.decode(Int.self, forKey: .version)
        minVersion = try container.decode(Int.self, forKey: .minVersion)
        features = try container.decodeIfPresent([String].self, forKey: .features) ?? []
        emulator = try container.decodeIfPresent(String.self, forKey: .emulator) ?? ""
        zutto = try container.decodeIfPresent(String.self, forKey: .zutto)
        keepsOthers = try container.decodeIfPresent(Bool.self, forKey: .keepsOthers)
        pictureBytes = try container.decodeIfPresent(Int.self, forKey: .pictureBytes)
    }

    /// The same, said by a window of this Zutto, which keeps the windows of others
    /// or not. Whoever makes a `hello` says which: one that does not keep them takes
    /// the session from another Zutto's window.
    public func naming(zutto: String, keepingOthers: Bool) -> WireHello {
        var hello = self

        hello.zutto = zutto
        hello.keepsOthers = keepingOthers ? true : nil

        return hello
    }

    /// The Zutto the window names, as a session takes it: none for an empty name or
    /// one longer than `zuttoBytes`.
    package var namedZutto: String? {
        guard let zutto, !zutto.isEmpty, zutto.utf8.count <= Self.zuttoBytes else {
            return nil
        }

        return zutto
    }

    /// The same, said by a window that takes this many bytes of pictures with a paint.
    public func taking(pictureBytes: Int) -> WireHello {
        var hello = self

        hello.pictureBytes = pictureBytes

        return hello
    }

    /// How many bytes of pictures a session sends the window at most with a paint.
    package var takenPictureBytes: Int {
        min(max(pictureBytes ?? 0, 0), Self.mostPictureBytes)
    }

    /// Whether the window reads the output with SwiftTerm, of whatever version. Every
    /// build of it names itself first and its version behind a mark (`EmulatorIdentity`):
    /// `SwiftTerm 1.99.6+1.99.6:`, `SwiftTerm+21d5ded0979a:`, `SwiftTerm-main:`.
    package var readsWithSwiftTerm: Bool {
        emulator.prefix { $0.isLetter || $0.isNumber } == "SwiftTerm"
    }

    /// What this build says of itself as a window.
    public static let current = WireHello(
        version: 1,
        minVersion: 1,
        features: [WireFeature.paint, WireFeature.hostShell],
        emulator: EmulatorIdentity.current
    )

    /// What this build says of itself as a session: a window's features, and that it
    /// takes watchers.
    public static let session = current.adding(WireFeature.watch)

    /// What this build says of itself as a watcher of a session (`WireFeature.watch`).
    public static let watcher = current.adding(WireFeature.watch)

    private func adding(_ feature: String) -> WireHello {
        WireHello(version: version, minVersion: minVersion, features: features + [feature], emulator: emulator)
    }

    /// What this side and a peer have in common: the newest version both speak, the
    /// features both name, and whether they read the output with the same emulator.
    ///
    /// - Returns: `nil` when they have no version in common, because one side's
    ///   newest is older than the other's oldest.
    public func agreement(with peer: WireHello) -> WireAgreement? {
        let agreed = min(version, peer.version)

        guard agreed >= max(minVersion, peer.minVersion) else {
            return nil
        }

        return WireAgreement(
            version: agreed,
            features: Set(features).intersection(peer.features),
            sameEmulator: !emulator.isEmpty && emulator == peer.emulator
        )
    }
}

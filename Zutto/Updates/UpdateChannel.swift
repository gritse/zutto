//
//  UpdateChannel.swift
//  Zutto
//

/// Which versions of Zutto are offered, in the words of the `auto-update-channel` setting.
nonisolated enum UpdateChannel: String, CaseIterable, Sendable {
    /// The releases: the entries of the appcast that name no channel.
    case stable

    /// The releases, and the versions still being tried out: the entries that name
    /// the `beta` channel too.
    case beta
}

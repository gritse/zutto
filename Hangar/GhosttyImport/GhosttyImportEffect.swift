//
//  GhosttyImportEffect.swift
//  Hangar
//

/// Side effects of the offer to copy the person's Ghostty settings.
nonisolated enum GhosttyImportEffect: Equatable, Sendable {
    /// Find out whether there is anything to offer.
    case check

    /// Remember that the question was asked, so that it never comes back.
    case rememberOffer

    /// Copy Ghostty's config, and the theme it names, into Hangar's own places.
    case copy
}

//
//  FakeGhosttyConfigImporter.swift
//  Hangar
//

/// Stands in for the importer in previews and tests: it reads and writes no file, and
/// by itself has nothing to offer.
final class FakeGhosttyConfigImporter: GhosttyConfigImporting {
    /// One thing the fake was asked to do.
    enum Call: Equatable {
        case rememberOffer
        case copy
    }

    /// Whether Ghostty settings are there to be copied, and Hangar has none.
    var hasSettingsToCopy = false

    /// Set to make `copy` fail.
    var error: GhosttyImportError?

    /// Everything the fake was asked to do, in order.
    private(set) var calls: [Call] = []

    private var wasOffered = false

    var isAvailable: Bool {
        hasSettingsToCopy && !wasOffered
    }

    func rememberOffer() {
        calls.append(.rememberOffer)
        wasOffered = true
    }

    func copy() throws(GhosttyImportError) {
        calls.append(.copy)

        if let error {
            throw error
        }
    }
}

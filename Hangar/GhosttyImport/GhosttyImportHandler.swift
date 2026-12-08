//
//  GhosttyImportHandler.swift
//  Hangar
//

import os

/// Carries out what the offer to copy the person's Ghostty settings asks for, and
/// reports the answers as actions.
final class GhosttyImportHandler {
    /// Receives an answer, as the action that tells the offer.
    var onAction: (GhosttyImportAction) -> Void = { _ in }

    private let importer: any GhosttyConfigImporting
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "GhosttyImport")

    /// - Parameter importer: What copies the person's Ghostty settings into Hangar's.
    init(importer: any GhosttyConfigImporting) {
        self.importer = importer
    }

    func execute(_ effect: GhosttyImportEffect) {
        switch effect {
        case .check:
            onAction(.checked(isAvailable: importer.isAvailable))

        case .rememberOffer:
            importer.rememberOffer()

        case .copy:
            copy()
        }
    }

    private func copy() {
        do {
            let summary = try importer.copy()

            onAction(.copied(summary))
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.failed(message: error.message))
        }
    }
}

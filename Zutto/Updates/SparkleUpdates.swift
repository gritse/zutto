//
//  SparkleUpdates.swift
//  Zutto
//

import Foundation
import os
import Sparkle

/// The updater: Sparkle 2, with its own windows, which offer a new version, download
/// it, check its signature and install it. The only file that imports Sparkle.
///
/// What it decides is in values that are tested on their own (`UpdateSettings`); this
/// hands them to Sparkle. The feed and the key are the build's, in Info.plist, and
/// nothing else names a feed: the delegate gives the one in Info.plist back, which wins
/// over a `SUFeedURL` in the user defaults.
final class SparkleUpdates: NSObject, AppUpdating, SPUUpdaterDelegate {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Updates")

    var onCanCheck: (Bool) -> Void = { _ in }

    /// Sparkle's own windows.
    private let userDriver = SPUStandardUserDriver(hostBundle: .main, delegate: nil)

    /// The updater, once the first settings made it. `nil` before.
    private var updater: SPUUpdater?

    /// What the updater goes by, which the delegate's answers come from.
    private var settings = UpdateSettings()

    /// Tells `onCanCheck` when the updater can be asked for a check, and when not.
    private var canCheckObservation: NSKeyValueObservation?

    func apply(_ settings: UpdateSettings) {
        let channelChanged = settings.channel != self.settings.channel

        self.settings = settings

        guard let updater else {
            start(with: settings)

            return
        }

        // The setter writes a user default and resets the cycle: only when it differs.
        if updater.automaticallyChecksForUpdates != settings.checksAutomatically {
            updater.automaticallyChecksForUpdates = settings.checksAutomatically
        }

        // A new channel is looked at now, when Zutto looks by itself at all.
        if channelChanged, settings.checksAutomatically {
            updater.resetUpdateCycle()
        }
    }

    /// Starts from the run loop, as what shows a window to the person does: the effect
    /// that asks for it returns at once.
    func checkForUpdates() {
        RunLoop.main.perform { [weak self] in
            self?.updater?.checkForUpdates()
        }
    }

    /// Makes the updater and starts it. A build that cannot be updated, as one
    /// without a key, says why in the log, and "Check for Updates…" stays greyed out.
    private func start(with settings: UpdateSettings) {
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: userDriver, delegate: self)

        self.updater = updater

        if updater.automaticallyChecksForUpdates != settings.checksAutomatically {
            updater.automaticallyChecksForUpdates = settings.checksAutomatically
        }

        do {
            try updater.start()
        } catch {
            Self.logger.error("The updater did not start: \(error.localizedDescription, privacy: .public)")

            return
        }

        canCheckObservation = updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            MainActor.assumeIsolated {
                self?.onCanCheck(updater.canCheckForUpdates)
            }
        }
    }

    // MARK: SPUUpdaterDelegate

    /// The feed in Info.plist, the build's, over one in the user defaults.
    func feedURLString(for updater: SPUUpdater) -> String? {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
    }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        settings.allowedChannels
    }

    /// Refuses every look Sparkle starts by itself while the settings say `off`:
    /// stopping the schedule is not enough, as Sparkle looks once more by itself when
    /// the channels changed.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        let kind: UpdateCheckKind = updateCheck == .updates ? .byHand : .scheduled

        guard settings.allows(kind) else {
            throw UpdateCheckRefused()
        }
    }
}

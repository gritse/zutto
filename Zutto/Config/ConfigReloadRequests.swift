//
//  ConfigReloadRequests.swift
//  Zutto
//

import Foundation
import os

/// The app's side of `zutto reload` (`ConfigReloadSignal`): a request for this app's
/// config folder reads the config again, as Reload Configuration does, and is answered
/// once the config was read; one for another folder, another Zutto's with its own
/// `ZUTTO_HOME`, is left to that one.
///
/// The folder is named afresh at each request, with its links followed then, as the
/// tool names it: one made after the launch, or a link put in its place, is matched.
/// Requests that come while one waits for its turn are answered by its reading.
final class ConfigReloadRequests {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Config")

    private let folder: URL
    private let center: any ConfigReloadCenter
    private let reload: () -> Void
    private let schedule: (@escaping () -> Void) -> Void
    private var observer: (any NSObjectProtocol)?

    /// The folders asked for whose reading is still to come, by their key.
    private var waiting: Set<String> = []

    /// - Parameters:
    ///   - folder: The folder this app reads its config from.
    ///   - reload: Reads the config again, as the menu's Reload Configuration does.
    ///   - schedule: Runs the reading on a later turn of the main run loop; a test
    ///     hands in its own.
    init(
        folder: URL,
        center: any ConfigReloadCenter,
        schedule: @escaping (@escaping () -> Void) -> Void = { RunLoop.main.perform($0) },
        reload: @escaping () -> Void
    ) {
        self.folder = folder
        self.center = center
        self.schedule = schedule
        self.reload = reload
    }

    /// Starts listening for requests.
    func start() {
        guard observer == nil else {
            return
        }

        observer = center.observe(ConfigReloadSignal.request) { [weak self] folder in
            self?.take(folder)
        }
    }

    func stop() {
        if let observer {
            center.stop(observer)
        }

        observer = nil
    }

    private func take(_ asked: String) {
        let key = ConfigReloadSignal.key(of: folder)

        guard asked == key else {
            return
        }

        let isFirst = waiting.isEmpty

        waiting.insert(key)

        guard isFirst else {
            return
        }

        schedule { [weak self] in
            self?.readAndAnswer()
        }
    }

    private func readAndAnswer() {
        let answered = waiting

        waiting = []
        Self.logger.notice("zutto reload: reading the config again")

        // The store takes the reading and its effects before this returns.
        reload()

        for key in answered.sorted() {
            center.post(ConfigReloadSignal.reloaded, object: key)
        }
    }
}

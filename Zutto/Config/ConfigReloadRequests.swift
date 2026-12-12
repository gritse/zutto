//
//  ConfigReloadRequests.swift
//  Zutto
//

import Foundation
import os

/// The app's side of `zutto reload` (`ConfigReloadSignal`): a request for this app's
/// config folder reads the config again, as Reload Configuration does, and is answered;
/// one for another folder, another Zutto's with its own `ZUTTO_HOME`, is left to that
/// one.
final class ConfigReloadRequests {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Config")

    private let key: String
    private let center: any ConfigReloadCenter
    private let reload: () -> Void
    private var observer: (any NSObjectProtocol)?

    /// - Parameters:
    ///   - folder: The folder this app reads its config from.
    ///   - reload: Reads the config again, as the menu's Reload Configuration does.
    init(folder: URL, center: any ConfigReloadCenter, reload: @escaping () -> Void) {
        key = ConfigReloadSignal.key(of: folder)
        self.center = center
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

    private func take(_ folder: String) {
        guard folder == key else {
            return
        }

        Self.logger.notice("zutto reload: reading the config again")
        reload()
        center.post(ConfigReloadSignal.reloaded, object: key)
    }
}

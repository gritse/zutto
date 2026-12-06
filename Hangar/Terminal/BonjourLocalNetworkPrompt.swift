//
//  BonjourLocalNetworkPrompt.swift
//  Hangar
//

import Foundation
import Network

/// Makes macOS ask whether Hangar may reach the local network, by looking for `ssh`
/// services there for a few seconds: the system asks the first time an app does that,
/// with the app's usage text, and lists the app under Privacy & Security ▸ Local
/// Network from then on. What is found is not used.
///
/// It looks once in the life of this build's settings, which is kept in the user
/// defaults: once the person has answered, looking again would ask nothing.
final class BonjourLocalNetworkPrompt: LocalNetworkAsking {
    /// The name under which the user defaults keep that the system was made to ask.
    static let askedKey = "localNetworkWasAskedFor"

    /// How long is looked for services: long enough for the system to ask.
    private static let browseTime = Duration.seconds(3)

    private let defaults: UserDefaults
    private let browse: () -> Void

    /// - Parameters:
    ///   - defaults: Where it is kept that the system was made to ask.
    ///   - browse: What makes the system ask. Without one, a look for services on
    ///     the local network. A test hands in something that looks for nothing.
    init(defaults: UserDefaults = .standard, browse: (() -> Void)? = nil) {
        self.defaults = defaults
        self.browse = browse ?? Self.browseForAMoment
    }

    func askOnce() {
        guard !defaults.bool(forKey: Self.askedKey) else {
            return
        }

        defaults.set(true, forKey: Self.askedKey)
        browse()
    }

    /// Looks for `ssh` services on the local network, and stops after a moment.
    static func browseForAMoment() {
        let browser = NWBrowser(for: .bonjour(type: "_ssh._tcp", domain: nil), using: .tcp)

        // The Network framework reports on a dispatch queue, and has no other
        // way: the main one, which nothing of ours is put on.
        browser.start(queue: .main)

        Task {
            try? await Task.sleep(for: browseTime)

            browser.cancel()
        }
    }
}

//
//  ConfigReloadSignal.swift
//  Zutto
//

import Foundation
import Synchronization

/// How `zutto reload` asks the running Zutto to read its config again: a distributed
/// notification whose object is the config folder's path, with its links followed.
/// Every running Zutto, debug or release, whose own folder that is reads its config, as
/// Reload Configuration does, and answers with a notification of its own with the same
/// object (`ConfigReloadRequests`).
///
/// It carries no data and launches nothing: any program of the person's can only have
/// a running Zutto read its own file again.
nonisolated enum ConfigReloadSignal {
    /// The tool's request.
    static let request = Notification.Name("com.secfolder.Zutto.config.reload")

    /// A Zutto's answer: it read the config again.
    static let reloaded = Notification.Name("com.secfolder.Zutto.config.reloaded")

    /// How long the tool waits for an answer.
    static let answerTime: TimeInterval = 2

    /// The folder as the signal names it: its path with the links followed
    /// (`realpath(3)`), so that the tool and the app name one folder alike, as `/tmp`
    /// and `/private/tmp`. A folder that is not there is named by its path.
    static func key(of folder: URL) -> String {
        let path = folder.standardizedFileURL.path

        guard let resolved = realpath(path, nil) else {
            return path
        }

        defer {
            free(resolved)
        }

        return String(cString: resolved)
    }

    /// Asks the Zutto that reads this folder to read it again, and waits for the first
    /// answer, running the main run loop, which distributed notifications need.
    ///
    /// - Returns: Whether one answered in time.
    static func ask(folder: String, within time: TimeInterval = answerTime) -> Bool {
        let center = DistributedNotificationCenter.default()
        let answered = Mutex(false)

        let observer = center.addObserver(forName: reloaded, object: folder, queue: nil) { _ in
            answered.withLock { $0 = true }
        }

        center.postNotificationName(request, object: folder, userInfo: nil, deliverImmediately: true)

        let deadline = Date(timeIntervalSinceNow: time)

        while !answered.withLock({ $0 }), Date() < deadline {
            RunLoop.main.run(mode: .default, before: min(deadline, Date(timeIntervalSinceNow: 0.05)))
        }

        center.removeObserver(observer)

        return answered.withLock { $0 }
    }
}

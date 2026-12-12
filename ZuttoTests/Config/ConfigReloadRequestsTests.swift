//
//  ConfigReloadRequestsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The app's side of `zutto reload`, against notifications in memory.
@MainActor
final class ConfigReloadRequestsTests {
    private let folder: TemporaryFolder
    private let center = FakeConfigReloadCenter()
    private var reloads = 0

    /// The readings waiting for their turn of the run loop.
    private var scheduled: [() -> Void] = []

    private func runScheduled() {
        let due = scheduled

        scheduled = []
        due.forEach { $0() }
    }

    init() throws {
        folder = try TemporaryFolder()
    }

    private func requests() -> ConfigReloadRequests {
        let requests = ConfigReloadRequests(folder: folder.url, center: center, schedule: { [unowned self] in scheduled.append($0) }) { [unowned self] in
            reloads += 1
        }

        requests.start()

        return requests
    }

    @Test func requestForItsFolderReloadsAndIsAnswered() {
        let requests = requests()
        let key = ConfigReloadSignal.key(of: folder.url)

        center.deliver(ConfigReloadSignal.request, object: key)

        #expect(reloads == 0)
        #expect(center.posted.isEmpty)

        runScheduled()

        #expect(reloads == 1)
        #expect(center.posted.map(\.name) == [ConfigReloadSignal.reloaded])
        #expect(center.posted.map(\.object) == [key])

        requests.stop()
    }

    @Test func requestForAnotherFolderIsLeftToItsZutto() {
        let requests = requests()

        center.deliver(ConfigReloadSignal.request, object: "/tmp/another")

        #expect(reloads == 0)
        #expect(center.posted.isEmpty)

        requests.stop()
    }

    @Test func folderIsNamedWithItsLinksFollowed() throws {
        let link = folder.url.appending(path: "link")

        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.url)

        #expect(ConfigReloadSignal.key(of: link) == ConfigReloadSignal.key(of: folder.url))
        #expect(ConfigReloadSignal.key(of: URL(filePath: "/tmp/")) == "/private/tmp")
    }

    @Test func stoppedRequestsHearNothing() {
        let requests = requests()

        requests.stop()
        center.deliver(ConfigReloadSignal.request, object: ConfigReloadSignal.key(of: folder.url))
        runScheduled()

        #expect(reloads == 0)
    }

    /// Requests that come before the reading are answered by it, once each folder.
    @Test func requestsThatWaitAreReadOnce() {
        let requests = requests()
        let key = ConfigReloadSignal.key(of: folder.url)

        center.deliver(ConfigReloadSignal.request, object: key)
        center.deliver(ConfigReloadSignal.request, object: key)
        center.deliver(ConfigReloadSignal.request, object: key)
        runScheduled()

        #expect(reloads == 1)
        #expect(center.posted.map(\.object) == [key])

        requests.stop()
    }

    /// A folder made after the launch is named with its links followed then, as the
    /// tool names it: `/tmp/…` is `/private/tmp/…` once it is there.
    @Test func folderMadeAfterTheStartIsMatched() throws {
        let short = try TemporaryFolder.short()
        let later = short.url.appending(path: "later")
        let requests = ConfigReloadRequests(folder: later, center: center, schedule: { $0() }) { [unowned self] in
            reloads += 1
        }

        requests.start()

        try FileManager.default.createDirectory(at: later, withIntermediateDirectories: true)

        let key = ConfigReloadSignal.key(of: later)

        #expect(key.hasPrefix("/private/tmp/"))

        center.deliver(ConfigReloadSignal.request, object: key)

        #expect(reloads == 1)

        requests.stop()
    }
}

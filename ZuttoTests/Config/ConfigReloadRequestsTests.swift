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

    init() throws {
        folder = try TemporaryFolder()
    }

    private func requests() -> ConfigReloadRequests {
        let requests = ConfigReloadRequests(folder: folder.url, center: center) { [unowned self] in
            reloads += 1
        }

        requests.start()

        return requests
    }

    @Test func requestForItsFolderReloadsAndIsAnswered() {
        let requests = requests()
        let key = ConfigReloadSignal.key(of: folder.url)

        center.deliver(ConfigReloadSignal.request, object: key)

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

        #expect(reloads == 0)
    }
}

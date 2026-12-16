//
//  AgentOrderTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the order: when a copy's folder was made.

extension AgentOrderTests {
    @Test func folderMadeLaterWasInstalledLater() throws {
        let folder = try TemporaryFolder()
        let first = folder.url.appending(path: "a").path
        let second = folder.url.appending(path: "b").path

        try FileManager.default.createDirectory(atPath: first, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(atPath: second, withIntermediateDirectories: false)

        let made = try #require(AgentOrder.installed(first))

        let later = try #require(AgentOrder.installed(second))

        #expect(later >= made)
        #expect(AgentOrder.installed(folder.url.appending(path: "none").path) == nil)

        try "x".write(toFile: first + "/f", atomically: false, encoding: .utf8)

        #expect(AgentOrder.installed(first) == made)
    }
}

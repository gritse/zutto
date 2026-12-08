//
//  AgentOrderTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Which copy of the agent keeps the catalog: the higher number first, then the copy
/// installed later; a folder's birth is when it was made, and stays so.
struct AgentOrderTests {
    @Test func higherNumberComesFirstThenTheLaterInstall() {
        #expect(AgentOrder(number: 2, installed: 1) > AgentOrder(number: 1, installed: 9))
        #expect(AgentOrder(number: 2, installed: 9) > AgentOrder(number: 2, installed: 1))
        #expect(!(AgentOrder(number: 2, installed: 5) > AgentOrder(number: 2, installed: 5)))
        #expect(AgentOrder(number: nil, installed: 5) == nil)
        #expect(AgentOrder(number: 3, installed: nil) == AgentOrder(number: 3, installed: 0))
    }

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

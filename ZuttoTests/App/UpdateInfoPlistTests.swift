//
//  UpdateInfoPlistTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// What Sparkle reads from the built app's Info.plist, which in a test run is the Debug
/// build's: a feed on the loopback, a public key that is one, and the settings that make
/// an update's signature, and the feed's, required.
struct UpdateInfoPlistTests {
    private func value(_ key: String) -> Any? {
        Bundle.main.object(forInfoDictionaryKey: key)
    }

    @Test func debugBuildReadsTheFeedOnTheLoopback() throws {
        let feed = try #require(value("SUFeedURL") as? String)
        let url = try #require(URL(string: feed))

        #expect(url.scheme == "http")
        #expect(url.host == "127.0.0.1")
        #expect(url.port == 8377)
        #expect(url.path == "/appcast.xml")
    }

    @Test func publicKeyIsAnEdDSAKey() throws {
        let key = try #require(value("SUPublicEDKey") as? String)
        let bytes = try #require(Data(base64Encoded: key))

        #expect(bytes.count == 32)
    }

    @Test(arguments: [
        ("SUEnableAutomaticChecks", true),
        ("SUAllowsAutomaticUpdates", false),
        ("SUVerifyUpdateBeforeExtraction", true),
        ("SUAllowsKeyRotationBeforeExtraction", false),
        ("SURequireSignedFeed", true),
        ("SURequireFeedBundleIdentifier", true),
    ])
    func sparkleGoesByZuttosSettings(key: String, expected: Bool) throws {
        let setting = try #require(value(key) as? Bool, "the built app has no \(key)")

        #expect(setting == expected)
    }

    /// A feed whose signature fails is ignored for good: Sparkle never falls back to
    /// taking it after a while, which would also let the key be rotated.
    @Test func feedThatFailsItsSignatureIsNeverTaken() throws {
        let interval = try #require(value("SUSignedFeedFailureExpirationInterval") as? Int)

        #expect(interval == 0)
    }

    /// Nothing about the Mac is sent, and the XPC services, which are for a sandboxed
    /// app, stay off.
    @Test(arguments: [
        "SUEnableSystemProfiling",
        "SUEnableInstallerLauncherService",
        "SUEnableDownloaderService",
        "SUEnableInstallerConnectionService",
        "SUEnableInstallerStatusService",
    ])
    func keyIsNotSet(key: String) {
        #expect(value(key) == nil)
    }
}

//
//  PrivacyStringsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// A program in a tab asks macOS for what Hangar is asked about: the question then
/// names Hangar, with a text Hangar has to bring. Without the text for a kind of
/// access, macOS ends the program that asks, or refuses without a question. The texts
/// are build settings of the app, and this is the built app.
struct PrivacyStringsTests {
    @Test(arguments: [
        "NSLocalNetworkUsageDescription",
        "NSAppleEventsUsageDescription",
        "NSMicrophoneUsageDescription",
        "NSCameraUsageDescription",
        "NSBluetoothAlwaysUsageDescription",
        "NSDesktopFolderUsageDescription",
        "NSDocumentsFolderUsageDescription",
        "NSDownloadsFolderUsageDescription",
        "NSNetworkVolumesUsageDescription",
        "NSRemovableVolumesUsageDescription",
        "NSContactsUsageDescription",
        "NSCalendarsUsageDescription",
        "NSCalendarsFullAccessUsageDescription",
        "NSRemindersUsageDescription",
        "NSRemindersFullAccessUsageDescription",
        "NSPhotoLibraryUsageDescription",
        "NSSystemAdministrationUsageDescription",
    ])
    func builtAppSaysWhyAProgramInItAsks(key: String) throws {
        let text = try #require(Bundle.main.object(forInfoDictionaryKey: key) as? String, "the built app has no \(key)")

        #expect(text.hasPrefix("A program running in Hangar would like to "))
        #expect(text.hasSuffix("."))
    }

    /// Hangar's own `ssh` reaches the machines in the list, a Mac on the local network
    /// among them: macOS asks about it as Hangar, with this text.
    @Test func localNetworkTextSaysHangarReachesTheMachinesItLists() throws {
        let text = try #require(Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") as? String)

        #expect(text.contains("remotes.json"))
    }
}

//
//  PrivacyStringsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

/// A program in a tab asks macOS for what Zutto is asked about: the question then
/// names Zutto, with a text Zutto has to bring. Without the text for a kind of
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

        #expect(text.hasPrefix("A program running in Zutto would like to "))
        #expect(text.hasSuffix("."))
    }

    /// Zutto's own `ssh` reaches the machines in the list, a Mac on the local network
    /// among them: macOS asks about it as Zutto, with this text.
    @Test func localNetworkTextSaysZuttoReachesTheMachinesItLists() throws {
        let text = try #require(Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") as? String)

        #expect(text.contains("remotes.json"))
    }
}

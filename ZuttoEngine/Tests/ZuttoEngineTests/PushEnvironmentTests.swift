//
//  PushEnvironmentTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// Which of Apple's two services an app is reached by, from what it was signed with.
struct PushEnvironmentTests {
    /// A profile as Xcode puts one into an app: a property list with binary data around it.
    private static func profile(_ entitlements: String) -> Data {
        let list = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Name</key><string>iOS Team Provisioning Profile</string>
        <key>Entitlements</key><dict>\(entitlements)<key>get-task-allow</key><true/></dict></dict></plist>
        """

        return Data([0x30, 0x82, 0xFF, 0x00]) + Data(list.utf8) + Data([0xA0, 0x82, 0x00, 0xFE])
    }

    private static func entitled(_ word: String) -> String {
        "<key>aps-environment</key><string>\(word)</string>"
    }

    @Test func aProfileForDevelopmentMeansTheSandbox() {
        #expect(PushEnvironment(profile: Self.profile(Self.entitled("development")), isSimulator: false) == .sandbox)
        #expect(PushEnvironment(profile: Self.profile(Self.entitled("production")), isSimulator: false) == .production)
    }

    @Test func withoutAProfileThatSaysOtherwiseItIsProduction() {
        let whole = Self.profile(Self.entitled("development"))

        #expect(PushEnvironment(profile: nil, isSimulator: false) == .production)
        #expect(PushEnvironment(profile: Self.profile(""), isSimulator: false) == .production)
        #expect(PushEnvironment(profile: Data(), isSimulator: false) == .production)
        #expect(PushEnvironment(profile: whole.dropLast(40), isSimulator: false) == .production)
        #expect(PushEnvironment(profile: Data("<?xml <</plist>".utf8), isSimulator: false) == .production)

        // What is cut out of other data has other indices.
        #expect(PushEnvironment(profile: (Data([1, 2, 3]) + whole).dropFirst(3), isSimulator: false) == .sandbox)
    }

    @Test func theSimulatorIsReachedByTheSandboxAlone() {
        #expect(PushEnvironment(profile: nil, isSimulator: true) == .sandbox)
        #expect(PushEnvironment(profile: Self.profile(Self.entitled("production")), isSimulator: true) == .sandbox)
    }
}

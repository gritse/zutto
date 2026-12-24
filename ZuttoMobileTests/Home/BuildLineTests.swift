//
//  BuildLineTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoMobile
import ZuttoProtocol

/// What the end of Home says of a build, word for word.
struct BuildLineTests {
    @Test func personsBuildSaysItsReleaseNumberCommitAndCatalogVersion() {
        let line = BuildLine(.sample(version: "0.1.8", number: "3", commit: AppCommit(name: "a99aeb4c")))

        #expect(english(line.app) == "Zutto 0.1.8 (3)")
        #expect(english(line.commit) == "Built from a99aeb4c")
        #expect(english(line.catalog) == "Catalog version 4")
        #expect(line.reach == nil)
    }

    @Test func buildOfACheckoutWithChangesSaysSo() {
        let line = BuildLine(.sample(commit: AppCommit(name: "a99aeb4c", hasChanges: true)))

        #expect(english(line.commit) == "Built from a99aeb4c, with changes")
    }

    @Test func buildThatKnowsNoCommitSaysSo() {
        let line = BuildLine(.sample(commit: nil))

        #expect(english(line.commit) == "Built from a commit that is not known")
    }

    @Test func buildThatSpeaksSeveralCatalogVersionsNamesTheLeastAndTheNewest() {
        let line = BuildLine(.sample(catalog: CatalogVersion(version: 5, minVersion: 4)))

        #expect(english(line.catalog) == "Catalog versions 4 to 5")
    }

    @Test func debugBuildSaysWhichAgentsItReaches() throws {
        let line = BuildLine(.sample(kind: .debug))

        #expect(english(try #require(line.reach)) == "Debug build: it reaches the agents of Debug Zuttos only")
    }

    @Test func lineOfTheAppThatHostsTheTestsSaysItsOwnVersionAndNumber() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let number = try #require(info["CFBundleVersion"] as? String)

        #expect(english(BuildLine(.ofThisApp).app) == "Zutto \(version) (\(number))")
    }

    /// A line as an English reader has it.
    private func english(_ text: LocalizedStringResource) -> String {
        var text = text
        text.locale = Locale(identifier: "en_US")

        return String(localized: text)
    }
}

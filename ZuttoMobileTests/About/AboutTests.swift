//
//  AboutTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoMobile

/// What "About Zutto" has to say.
@MainActor
struct AboutTests {
    @Test func whatOthersMadeIsThereWithItsLicense() throws {
        let names = License.all.map(\.name)

        #expect(names == ["Claude logo", "swift-atomics", "swift-collections", "swift-crypto", "swift-nio", "swift-nio-ssh", "swift-nio-transport-services", "SwiftTerm"])

        for license in License.all {
            #expect(try #require(license.text).count > 100, "\(license.name)")
        }

        // The notice stands behind the license.
        #expect(License.all.first { $0.name == "swift-crypto" }?.text?.contains("The SwiftCrypto Project licenses this file to you under the Apache License, version 2.0") == true)
    }

    @Test func aParagraphIsOneLineAndTheRestStaysApart() {
        let text = """
            A Title

            Copyright (c) 2019 Somebody with a name that is longer than fifty characters
            Copyright (c) 2020 Another one

               Permission is hereby granted, free of charge, to any person obtaining
               a copy of this software.

            This product contains something else, which is said in these words:
              * LICENSE (MIT):
            """

        #expect(License.unwrapped(text) == """
            A Title

            Copyright (c) 2019 Somebody with a name that is longer than fifty characters
            Copyright (c) 2020 Another one

            Permission is hereby granted, free of charge, to any person obtaining a copy of this software.

            This product contains something else, which is said in these words:
            * LICENSE (MIT):
            """)
    }

    @Test func aPageWithoutAnAddressIsNotShown() {
        #expect(AboutLink(title: "Support", address: "").url == nil)
    }

    /// App Review wants the privacy policy in the app, and App Store Connect has the first two addresses as well.
    @Test func thePagesOnTheWebAreAllShown() {
        #expect(AboutLink.all.map(\.id) == ["Privacy Policy", "Support", "Source Code"])
        #expect(AboutLink.all.map { $0.url?.scheme } == ["https", "https", "https"])
        #expect(AboutLink.all.map { $0.url?.host() } == ["zutto.sh", "zutto.sh", "github.com"])
        #expect(AboutLink.all.prefix(2).map { $0.url?.path() } == ["/privacy", "/support"])
    }

    /// A chapter's address is made of its title, so it goes with it.
    @Test func theChapterOnKeepingTabsIsInTheREADME() throws {
        let readme = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../README.md"), encoding: .utf8)
        let chapters = readme.split(separator: "\n").filter { $0.hasPrefix("#") }.map { line in
            line.drop { $0 == "#" || $0 == " " }.lowercased()
                .filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }
                .replacing(" ", with: "-")
        }

        #expect(chapters.contains(try #require(AboutLink.keepingTabs.url?.fragment())))
    }
}

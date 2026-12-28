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
        #expect(AboutLink.all.map(\.id) == ["Privacy Policy", "Support", "Source Code"])

        for link in AboutLink.all where !link.address.isEmpty {
            #expect(link.url?.scheme == "https", "\(link.id)")
        }
    }
}

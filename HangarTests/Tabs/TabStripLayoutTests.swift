//
//  TabStripLayoutTests.swift
//  HangarTests
//

import CoreGraphics
import Testing
@testable import HangarKit

struct TabStripLayoutTests {
    @Test func tabsThatFitShareTheWidthEqually() {
        #expect(TabStripLayout.tabWidth(sharing: 800, among: 4) == 200)
        #expect(TabStripLayout.tabWidth(sharing: 800, among: 1) == 800)
    }

    @Test func tabIsNeverNarrowerThanTheMinimum() {
        #expect(TabStripLayout.minimumTabWidth == 120)
        #expect(TabStripLayout.tabWidth(sharing: 800, among: 30) == 120)
    }

    @Test func tabsThatJustFitAtTheMinimumAreExactlyThatWide() {
        #expect(TabStripLayout.tabWidth(sharing: 600, among: 5) == 120)
        #expect(TabStripLayout.tabWidth(sharing: 600, among: 6) == 120)
    }

    @Test func stripWithoutTabsHasTheMinimumWidthToOffer() {
        #expect(TabStripLayout.tabWidth(sharing: 800, among: 0) == 120)
    }

    @Test func stripWithoutWidthYetStillGivesTheMinimum() {
        #expect(TabStripLayout.tabWidth(sharing: 0, among: 3) == 120)
    }
}

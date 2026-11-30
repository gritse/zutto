//
//  ArrayIdentifiableTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct ArrayIdentifiableTests {
    private let tabs = Workspace.sample(tabs: [1, 2, 3]).tabs

    @Test func idsOtherThanOneAreTheRestInOrder() {
        #expect(tabs.ids(otherThan: tabID(2)) == [tabID(1), tabID(3)])
    }

    @Test func idsOtherThanTheOnlyElementAreNone() {
        #expect(Workspace.sample(tabs: [1]).tabs.ids(otherThan: tabID(1)).isEmpty)
    }

    @Test func idsOtherThanAnUnknownElementAreNone() {
        #expect(tabs.ids(otherThan: tabID(9)).isEmpty)
    }

    @Test func idsAfterOneAreThoseThatFollowIt() {
        #expect(tabs.ids(after: tabID(1)) == [tabID(2), tabID(3)])
    }

    @Test func idsAfterTheLastElementAreNone() {
        #expect(tabs.ids(after: tabID(3)).isEmpty)
    }

    @Test func idsAfterAnUnknownElementAreNone() {
        #expect(tabs.ids(after: tabID(9)).isEmpty)
    }
}

//
//  ArrayIdentifiableTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

struct ArrayIdentifiableTests {
    private let tabs = Workspace.sample(tabs: [1, 2, 3]).tabs

    @Test func elementIsFoundByItsId() {
        #expect(tabs[id: tabID(2)] == tabs[1])
        #expect(tabs.firstIndex(id: tabID(2)) == 1)
    }

    @Test func unknownIdFindsNothing() {
        #expect(tabs[id: tabID(9)] == nil)
        #expect(tabs.firstIndex(id: tabID(9)) == nil)
    }

    @Test func changingAnElementByItsIdChangesThatOneWhereItIs() {
        var changed = tabs

        changed[id: tabID(2)]?.name = "Deploy"

        #expect(changed.map(\.name) == [nil, "Deploy", nil])
        #expect(changed.map(\.id) == tabs.map(\.id))
    }

    @Test func changingAnElementThatIsNotThereChangesNothing() {
        var changed = tabs

        changed[id: tabID(9)]?.name = "Deploy"
        changed[id: tabID(9)] = tabs[0]

        #expect(changed == tabs)
    }

    @Test func settingAnElementToNothingLeavesItThere() {
        var changed = tabs

        changed[id: tabID(2)] = nil

        #expect(changed == tabs)
    }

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

//
//  WorkspaceIconChoiceTests.swift
//  HangarTests
//

import AppKit
import Testing
@testable import HangarKit

@MainActor
struct WorkspaceIconChoiceTests {
    @Test func everyIconIsASymbolTheSystemHas() {
        let missing = WorkspaceIconChoice.all.filter { icon in
            NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil) == nil
        }

        #expect(missing.isEmpty)
    }

    @Test func listHasFortyIconsAndNoneTwice() {
        #expect(WorkspaceIconChoice.all.count == 40)
        #expect(Set(WorkspaceIconChoice.all).count == 40)
    }

    @Test func defaultSymbolIsInTheList() {
        #expect(WorkspaceIconChoice(symbol: WorkspaceIconChoice.defaultSymbol) != nil)
    }

    @Test func symbolOutsideTheListIsNoIcon() {
        #expect(WorkspaceIconChoice(symbol: "trash") == nil)
        #expect(WorkspaceIconChoice(symbol: "") == nil)
    }

    @Test func everyColorIsReadByItsName() {
        #expect(WorkspaceColor.allCases.map(\.rawValue) == ["red", "orange", "yellow", "green", "blue", "purple", "pink", "gray"])
        #expect(WorkspaceColor(rawValue: "ultraviolet") == nil)
    }
}

//
//  TypedNumberTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What a number field gives: what was typed, and nothing for a field that was only
/// passed through.
struct TypedNumberTests {
    @Test func fieldThatWasNotTypedInGivesNothing() {
        #expect(TypedNumber(80).typed == nil)
        #expect(TypedNumber(12.34567891).typed == nil)
    }

    @Test func typedNumberIsGiven() {
        var field = TypedNumber(80)

        field.text = "90"

        #expect(field.typed == 90)
    }

    @Test func textThatIsNoNumberGivesNothing() {
        var field = TypedNumber(80)

        field.text = "8o"

        #expect(field.typed == nil)
    }

    /// The config was read again while the field had the keyboard.
    @Test func untouchedFieldShowsTheNewNumberAndGivesNothing() {
        var field = TypedNumber(80)

        field.follow(100)

        #expect(field == TypedNumber(100))
        #expect(field.typed == nil)
    }

    @Test func whatIsBeingTypedStaysWhenTheSettingChanges() {
        var field = TypedNumber(80)

        field.text = "9"
        field.follow(100)

        #expect(field.text == "9")
        #expect(field.typed == 9)
    }
}

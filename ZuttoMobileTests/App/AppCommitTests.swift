//
//  AppCommitTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoMobile

/// How the commit that a build wrote into the app is read.
struct AppCommitTests {
    @Test func nameAsTheBuildWroteItIsTheCommit() {
        #expect(AppCommit(written: "a99aeb4c\n") == AppCommit(name: "a99aeb4c", hasChanges: false))
    }

    @Test func plusAfterTheNameSaysTheCheckoutHadChanges() {
        #expect(AppCommit(written: "a99aeb4c+\n") == AppCommit(name: "a99aeb4c", hasChanges: true))
    }

    @Test func wholeNameIsTaken() {
        let name = String(repeating: "0123456789abcdef", count: 3).prefix(40)

        #expect(AppCommit(written: String(name))?.name == String(name))
    }

    @Test(arguments: ["", "\n", "+", "unknown", "a99ae", "A99AEB4C", "a99aeb4c++", "a99aeb4c dirty", "a99aeb4cé"])
    func textThatNamesNoCommitIsNone(text: String) {
        #expect(AppCommit(written: text) == nil)
    }
}

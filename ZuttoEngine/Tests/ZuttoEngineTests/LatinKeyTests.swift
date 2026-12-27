//
//  LatinKeyTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoEngine

@Suite
struct LatinKeyTests {
    @Test(arguments: [
        ("с", "c"), ("С", "c"), ("в", "d"), ("я", "z"), ("к", "r"), ("ф", "a"), ("у", "e"), ("д", "l"), ("г", "u"), ("ц", "w"),
        ("х", "["), ("ы", "s"), ("і", "s"), ("ў", "o"),
    ])
    func cyrillicLetterIsTheKeyInItsPlace(letter: String, key: String) {
        #expect(LatinKey.of(letter) == key)
    }

    @Test(arguments: ["c", "C", "1", "/", "ą", "你", "\n", "", "сс", "привет"])
    func anythingElseIsNone(typed: String) {
        #expect(LatinKey.of(typed) == nil)
    }
}

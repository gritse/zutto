//
//  ComparableClampedTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

struct ComparableClampedTests {
    @Test(arguments: [(-5, 0), (0, 0), (4, 4), (10, 10), (12, 10)])
    func valueIsKeptInsideTheRange(value: Int, expected: Int) {
        #expect(value.clamped(to: 0...10) == expected)
    }
}

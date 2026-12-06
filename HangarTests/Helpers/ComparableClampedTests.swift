//
//  ComparableClampedTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

struct ComparableClampedTests {
    @Test(arguments: [(-5, 0), (0, 0), (4, 4), (10, 10), (12, 10)])
    func valueIsKeptInsideTheRange(value: Int, expected: Int) {
        #expect(value.clamped(to: 0...10) == expected)
    }
}

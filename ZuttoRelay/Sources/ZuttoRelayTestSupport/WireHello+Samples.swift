//
//  WireHello+Samples.swift
//  ZuttoTests
//

@testable import ZuttoProtocol
@testable import ZuttoRelay

extension WireHello {
    /// A `hello` of version 1 with a fixed emulator, so that a test does not depend on
    /// the SwiftTerm it was built with.
    static let sample = WireHello(
        version: 1,
        minVersion: 1,
        features: [WireFeature.paint],
        emulator: "SwiftTerm+6d86d9f71f35:"
    )
}

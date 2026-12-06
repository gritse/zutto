//
//  SeenOutputs.swift
//  HangarTests
//

@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Reads what a session side has for the window, from the moment it is made: the
/// outputs as they come, and whether the stream has ended. A test looks at it when
/// it has waited for what it expects.
@MainActor
final class SeenOutputs {
    private(set) var outputs: [RelayOutput] = []
    private(set) var hasEnded = false

    init(_ session: any ShellRelaying) {
        Task { [outputs = session.outputs] in
            for await output in outputs {
                self.outputs.append(output)
            }

            self.hasEnded = true
        }
    }

    /// What the shell printed so far, as text.
    var printed: String {
        let bytes = outputs.flatMap { output -> [UInt8] in
            if case .shellPrinted(let bytes, _) = output { bytes } else { [] }
        }

        return String(decoding: bytes, as: UTF8.self)
    }
}

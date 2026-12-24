//
//  SeenOutputs.swift
//  ZuttoTests
//

@testable import ZuttoRelay

/// Reads what a session side has for the window, from the moment it is made: the
/// outputs as they come, and whether their stream has ended. A test looks at it when
/// it has waited for what it expects.
@MainActor
final class SeenOutputs {
    private(set) var outputs: [RelayOutput] = []
    private(set) var hasEnded = false

    /// - Parameter shown: Told how many bytes of the shell's output each output
    ///   read, as a window says what it has shown: a test whose shell prints more
    ///   than a session lets wait unshown gives them back with it.
    init(_ outputs: AsyncStream<RelayOutput>, shown: @escaping @MainActor (Int) -> Void = { _ in }) {
        Task {
            for await output in outputs {
                self.outputs.append(output)

                if case .shellPrinted(_, let read) = output {
                    shown(read)
                }
            }

            self.hasEnded = true
        }
    }

    /// The titles so far, in order.
    var titles: [String] {
        outputs.compactMap { output in
            if case .titleChanged(let title) = output { title } else { nil }
        }
    }

    /// How often the shell said so far that it may be in another folder: once for
    /// each read of its output that had its script's signal or a report of the
    /// folder in it.
    var directoryReports: Int {
        outputs.filter { $0 == .directoryReported }.count
    }

    /// The status the shell ended with, once it has: `nil` inside for one that the
    /// system did not say.
    var exit: Int32?? {
        for case .shellExited(let code) in outputs {
            return .some(code)
        }

        return nil
    }

    /// What the shell printed so far, as text.
    var printed: String {
        let bytes = outputs.flatMap { output -> [UInt8] in
            if case .shellPrinted(let bytes, _) = output { bytes } else { [] }
        }

        return String(decoding: bytes, as: UTF8.self)
    }
}

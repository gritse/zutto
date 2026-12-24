//
//  RenewedKeysTests.swift
//  Zutto
//

#if os(macOS)
import Foundation
import Testing
import ZuttoSSH

/// What a connection keeps while the machine renews its keys, against the Mac's own
/// `sshd` told to renew them after every megabyte (`RekeyLimit 1M`). OpenSSH does that
/// by itself only after 64 GB with the ciphers this package speaks, or after a time
/// where a machine was told one, and the SSH library's own server never does: so only
/// this server shows it.
@Suite(.serialized, .timeLimit(.minutes(2)))
struct RenewedKeysTests {
    /// How often the run is made, 1 unless `ZUTTO_SSH_RUNS` says more.
    static let runs = Array(1...max(Int(ProcessInfo.processInfo.environment["ZUTTO_SSH_RUNS"] ?? "") ?? 1, 1))

    /// The requirement, whole: 20 MB of output, typing meanwhile and a program started
    /// after every megabyte, with nothing lost and nothing out of order.
    ///
    /// The pinned library does not meet all of it (`PinnedLibrary`). What it loses is
    /// recorded as a known issue until the pin is mended: with that marker left in
    /// place, a library that loses nothing fails this test. Everything else is
    /// expected of the pinned library too, outside the marker, so that it hides
    /// nothing more than the loss: what did arrive is in order, the machine still
    /// answers, and what was typed is never missing in silence. Either all of it came
    /// back, or its program was ended and says that a write failed, and says no more
    /// of that write than the kind of error.
    @Test(arguments: runs)
    func nothingIsLostWhileTheMachineRenewsItsKeys(run number: Int) async throws {
        let run = try await RenewalRun.make()

        print("renewed keys, run \(number): \(run.isWhole ? "whole" : "NOT whole"): \(run)")

        #expect(run.renewals >= 15, "the server renewed its keys \(run.renewals) times")
        #expect(run.isInOrder, "what arrived of the output is not the numbers in order")
        #expect(run.isEchoTheBeginning, "what came back is not the beginning of what was typed")
        #expect(run.provedAtEnd, "the machine did not answer at the end")
        #expect(run.startTroubles.allSatisfy { $0 == .programNotStarted }, "\(run.startTroubles)")
        #expect(run.outputEnd == .exited(0) || run.outputEnd == .closedHere, "\(run.outputEnd)")

        switch run.echoEnd {
        case .exited(0):
            #expect(run.echoed == run.typed)

        case .cutOff(.writeFailed(let words)):
            #expect(words == "NIOSSHError.protocolViolation")

        // All of it came back, and the end of the input was what the library lost.
        case .closedHere where run.echoed == run.typed:
            break

        default:
            Issue.record("typed bytes are missing, and their program ended as \(run.echoEnd)")
        }

        withKnownIssue("swift-nio-ssh 0.15.5 throws away what a channel sends while keys are renewed") {
            #expect(run.arrived == RenewalRun.bytes, "output stopped at \(run.arrived) bytes")
            #expect(run.outputEnd == .exited(0))
            #expect(run.echoed == run.typed, "\(run.echoed) of \(run.typed) typed bytes came back")
            #expect(run.echoEnd == .exited(0))
            #expect(run.answered == run.started, "\(run.answered) of \(run.started) programs ran")
        } when: {
            PinnedLibrary.losesWhatIsSentWhileKeysAreRenewed
        }
    }
}
#endif

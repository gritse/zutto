//
//  RenewalRun.swift
//  Zutto
//

#if os(macOS)
import CryptoKit
import Foundation
import Synchronization
import ZuttoSSH

/// One connection to an `sshd` that renews its keys after every megabyte, used as a
/// tab would use it: a program that prints 20 MB, another that is typed into all the
/// while, and a program started after every megabyte that came. It says what came of
/// each, and fails nothing itself.
struct RenewalRun: CustomStringConvertible {
    /// How much the printing program prints: 2 000 000 lines of nine digits.
    static let lines = 2_000_000
    static let bytes = lines * 10

    /// How much of the output arrived, and whether it was the numbers in order.
    var arrived = 0
    var isInOrder = true
    var outputEnd = SSHProgramEnd.notYet

    /// What was typed, what of it came back, and how the program it was typed to
    /// ended.
    var typed = 0
    var echoed = 0
    var isEchoWhole = true
    var isEchoTheBeginning = true
    var echoEnd = SSHProgramEnd.notYet

    /// The programs started in the middle, and those that ran and said their word.
    var started = 0
    var answered = 0
    var startTroubles: [SSHTrouble] = []

    /// Whether the machine still answered at the end, and how often the keys were
    /// renewed.
    var provedAtEnd = false
    var renewals = 0

    var isWhole: Bool {
        arrived == Self.bytes && isInOrder && outputEnd == .exited(0)
            && echoed == typed && isEchoWhole && echoEnd == .exited(0)
            && answered == started && provedAtEnd
    }

    var description: String {
        """
        \(renewals) renewals; output \(arrived) of \(Self.bytes) bytes\(isInOrder ? "" : ", out of order"), ended \(outputEnd); \
        typed \(typed) bytes, \(echoed) came back\(isEchoWhole ? "" : ", not the same"), ended \(echoEnd); \
        \(answered) of \(started) programs started in the middle ran\(startTroubles.isEmpty ? "" : " (\(startTroubles))"); \
        the machine \(provedAtEnd ? "answered" : "did not answer") at the end
        """
    }

    static func make() async throws -> RenewalRun {
        let key = SSHSigner(p256: P256.Signing.PrivateKey())
        let sshd = try SystemSSHD(options: ["RekeyLimit 1M"], authorized: [key])

        defer { sshd.stop() }

        let link = try await SSHConnector().link(to: sshd.server(hostKey: sshd.hostKey), as: key, limits: SSHLimits(write: .seconds(5)))

        defer { link.close() }

        var run = RenewalRun()

        let echo = try await link.run("cat", within: .seconds(5))
        let printer = try await link.run("awk 'BEGIN { for (i = 0; i < \(lines); i++) printf \"%09d\\n\", i }'", within: .seconds(5))
        let echoed = Collected(echo)

        // The typing: a numbered line every fifth of a millisecond, for as long as
        // the output comes.
        let typing = Task {
            var sent: [UInt8] = []
            var number = 0

            while !Task.isCancelled {
                let line = Array(String(format: "typed %08d\n", number).utf8)

                echo.send(line)
                sent += line
                number += 1

                try? await Task.sleep(for: .microseconds(200))
            }

            return sent
        }

        // The output, checked as it comes: every line is the number after the one
        // before. A program is started after each megabyte, and is not waited for
        // here, so that the output is read on.
        let arrived = Mutex(0)

        let checking = Task {
            var check = NumberedLines()
            var megabytes = 0
            var starts: [Task<Result<Bool, SSHTrouble>, Never>] = []

            for await chunk in printer.received {
                check.take(chunk)
                arrived.withLock { $0 = check.count }

                while check.count >= (megabytes + 1) << 20 {
                    megabytes += 1

                    starts.append(Task {
                        do throws(SSHTrouble) {
                            let program = try await link.run("echo started", within: .seconds(5))

                            return .success(await output(of: program) == "started\n")
                        } catch {
                            return .failure(error)
                        }
                    })
                }
            }

            var results: [Result<Bool, SSHTrouble>] = []

            for start in starts {
                results.append(await start.value)
            }

            return (check, results)
        }

        // Output that does not get on for five seconds has stopped, and is ended by
        // ending its program.
        var last = (count: -1, at: ContinuousClock.now)

        while arrived.withLock({ $0 }) < bytes {
            let count = arrived.withLock { $0 }

            if count != last.count {
                last = (count, .now)
            } else if ContinuousClock.now - last.at > .seconds(5) {
                printer.close()

                break
            }

            try? await Task.sleep(for: .milliseconds(20))
        }

        let (check, results) = await checking.value

        run.arrived = check.count
        run.isInOrder = check.isInOrder
        run.started = results.count
        run.outputEnd = await printer.ended(within: .seconds(5))

        for result in results {
            switch result {
            case .success(true): run.answered += 1
            case .success(false): break
            case .failure(let trouble): run.startTroubles.append(trouble)
            }
        }

        typing.cancel()

        let sent = await typing.value

        _ = await eventually { echoed.count >= sent.count }

        run.typed = sent.count
        run.echoed = echoed.count
        run.isEchoWhole = echoed.all == sent
        run.isEchoTheBeginning = sent.starts(with: echoed.all)

        echo.close()
        run.echoEnd = await echo.ended(within: .seconds(5))

        run.provedAtEnd = await link.proves(within: .seconds(3))
        run.renewals = sshd.renewals

        return run
    }
}
#endif

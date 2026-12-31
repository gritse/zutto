//
//  HolderStatusEnteredTests.swift
//  ZuttoAgentTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The agent's watch of a holder (`HolderStatusWatch`), with a real session served in
/// the test's process and a clock the test sets for each of the two. A holder that
/// says the times its program's states began has them handed on as they are. One
/// whose clock says no moment tells its watchers the records without a time, as a
/// holder from before the times does: the watch then takes the times itself, from the
/// changes it heard, and never for its first report.
@Suite(.serialized)
@MainActor
struct HolderStatusEnteredTests {
    /// A session that is being served, and what the test holds of it.
    private struct Served {
        /// Holds the folder the socket is in, which goes with it.
        let folder: TemporaryFolder

        let path: String
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
        let log: LogLines
        let signals: AsyncStream<Int32>.Continuation
        let serving: Task<Int32, Never>
    }

    /// Times no test runs into.
    private nonisolated static var patient: SessionTimes {
        var times = SessionTimes()

        times.firstWindow = .seconds(300)
        times.socketCheck = .seconds(300)
        times.socketCheckTolerance = .zero

        return times
    }

    /// A session with a shell that runs, as a holder of the catalog's has.
    ///
    /// - Parameter wallClock: The session's clock: without one it says no moment.
    private func serve(wallClock: @escaping @Sendable () -> Int? = { nil }) throws -> Served {
        let folder = try TemporaryFolder()
        let path = folder.url.path + "/s"
        let inbox = RelayInbox()
        let shell = FakeShell(processes: ShellProcesses(shell: 500, foreground: 500))
        let session = RelaySession(inbox: inbox, shell: shell, wallClock: wallClock)
        let log = LogLines()
        let listener = try SessionListener(path: path, log: log.log)
        let (signals, signal) = AsyncStream.makeStream(of: Int32.self)

        let serving = Task {
            let status = await SessionProcess.serve(
                listener: listener,
                session: session,
                signals: signals,
                times: Self.patient,
                log: log.log,
                shell: .sample
            )

            // A process would exit here. In a test the session is let go of.
            session.close()

            return status
        }

        return Served(folder: folder, path: path, session: session, inbox: inbox, shell: shell, log: log, signals: signal, serving: serving)
    }

    /// Ends the session, as its process is told to end, and its shell with it.
    private func end(_ served: Served) async {
        served.signals.yield(SIGTERM)

        await waitUntil { served.log.contains("Signal \(SIGTERM) arrived") }

        served.shell.become(nil)
        served.inbox.put(.shellExited(code: 0))

        _ = await served.serving.value
    }

    /// The program in the session reports a state, of itself or of a task it
    /// started: printed on a thread, as a shell does.
    ///
    /// - Parameter message: What it says of it, as base64.
    private func report(_ state: String, id: String = "", message: String? = nil, in served: Served) {
        // A report with an empty `id` is no report: the program itself names none.
        let named = id.isEmpty ? "" : ":id=\(id)"
        let said = message.map { ":msg=\($0)" } ?? ""
        let bytes = Array("\u{1B}]7501;state=\(state)\(named):app=test\(said)\u{07}".utf8)

        Thread.detachNewThread {
            served.inbox.shellPrinted(bytes)
        }
    }

    /// A watcher by hand, which says what the holder itself tells.
    private func probe(of served: Served) async throws -> WirePeer {
        let peer = WirePeer(try #require(DescriptorTransport(socket: try SessionSocket.connect(to: served.path))))

        peer.send(.hello(.watcher))

        await waitUntil { peer.frameCount >= 3 }

        return peer
    }

    private func statuses(_ peer: WirePeer) -> [[RelayProgramStatus]] {
        ((try? peer.events()) ?? []).compactMap { event in
            guard case .output(.programStatusChanged(let records)) = event else {
                return nil
            }

            return records
        }
    }

    /// The agent's watch of the session, and the reports it hands on.
    private func watch(_ served: Served, clock: FakeWallClock) throws -> (watch: HolderStatusWatch, heard: Collected<HolderStatusWatch.Heard>) {
        let heard = Collected<HolderStatusWatch.Heard>()
        let holder = HolderProcess(pid: getpid(), socket: served.path, started: 0, executable: "", isWatchable: true)

        let watch = HolderStatusWatch(holder: holder, log: served.log.log, wallClock: clock.read) { told in
            heard.add(told)
        }

        return (try #require(watch), heard)
    }

    private func statuses(_ heard: Collected<HolderStatusWatch.Heard>) -> [[CatalogProgramStatus]] {
        heard.all.compactMap { told in
            guard case .status(let records) = told else {
                return nil
            }

            return records
        }
    }

    private func record(_ state: String, id: String = "", entered: [String: Int]? = nil) -> CatalogProgramStatus {
        CatalogProgramStatus(id: id, state: state, app: "test", entered: entered)
    }

    /// The times a holder says are handed on as they are, in a watch's first report
    /// and in every one after it: the watch's own clock, which says another moment,
    /// is not asked. A record the holder says without a time, as when its clock could
    /// not say the moment, is the one the watch takes the time of, and only that one.
    @Test func watchHandsOnTheTimesAHolderSaysAndTakesItsOwnOnlyForARecordWithout() async throws {
        let holderClock = FakeWallClock(1000)
        let served = try serve(wallClock: holderClock.read)
        let probe = try await probe(of: served)

        report("working", in: served)
        await waitUntil { statuses(probe).count == 2 }

        let watching = try watch(served, clock: FakeWallClock(5000))

        await waitUntil { statuses(watching.heard).count == 1 }

        #expect(statuses(watching.heard) == [[record("working", entered: ["working": 1000])]])

        report("done", in: served)
        await waitUntil { statuses(watching.heard).count == 2 }

        let done = record("done", entered: ["working": 1000, "done": 1000])

        #expect(statuses(watching.heard).last == [done])

        // The holder's clock says no moment as a task's record comes.
        holderClock.set(nil)
        report("working", id: "task/1", in: served)
        await waitUntil { statuses(watching.heard).count == 3 }

        #expect(statuses(watching.heard).last == [done, record("working", id: "task/1", entered: ["working": 5000])])

        // The holder said the task without a time, and the watch keeps the one it took.
        holderClock.set(2000)
        report("done", in: served)
        await waitUntil { statuses(watching.heard).count == 4 && statuses(probe).count == 5 }

        #expect(statuses(watching.heard).last == [record("working", id: "task/1", entered: ["working": 5000]), done])
        #expect(statuses(probe).last?.map(\.entered) == [[:], [.working: 1000, .done: 1000]])

        watching.watch.cancel()
        probe.close()

        await end(served)
    }

    /// Another question while the program stays blocked: a holder that knows of it says that
    /// `blocked` began anew, and nothing of what is asked. One that says no times, as from before
    /// 0.1.9, says the same twice, and the watch, which cannot know, takes it for the same.
    @Test(arguments: [true, false])
    func anotherQuestionIsToldByItsMomentAlone(saysTimes: Bool) async throws {
        let clock = FakeWallClock(1_000)
        let served = try serve(wallClock: { saysTimes ? clock.read() : nil })
        let probe = try await probe(of: served)
        let watching = try watch(served, clock: clock)

        await waitUntil { statuses(watching.heard).count == 1 }
        // "approve Bash: touch one.txt", then "… two.txt".
        report("blocked", message: "YXBwcm92ZSBCYXNoOiB0b3VjaCBvbmUudHh0", in: served)
        await waitUntil { statuses(watching.heard).count == 2 }
        clock.set(60_000)
        report("blocked", message: "YXBwcm92ZSBCYXNoOiB0b3VjaCB0d28udHh0", in: served)
        await waitUntil { statuses(watching.heard).count == 3 && statuses(probe).count == 3 }

        #expect(statuses(watching.heard).suffix(2) == [
            [record("blocked", entered: ["blocked": 1_000])],
            [record("blocked", entered: ["blocked": saysTimes ? 60_000 : 1_000])],
        ])
        #expect(!String(decoding: WireFrame.encoded(probe.frames), as: UTF8.self).contains("touch"))

        watching.watch.cancel()
        probe.close()

        await end(served)
    }

    /// The first report of a watch says what the program does, since nobody knows
    /// when: it has no time. A change the watch hears has the moment it heard it,
    /// and the state before it still none; the same state again keeps its time. A
    /// second watch knows nothing of what the first one took: its first report has
    /// no times again, and it takes its own from there.
    @Test func watchTakesTheTimesOfTheChangesItHeardAndNoneForItsFirstReport() async throws {
        let served = try serve()
        let probe = try await probe(of: served)
        let clock = FakeWallClock(5000)

        report("working", in: served)
        await waitUntil { statuses(probe).count == 2 }

        let first = try watch(served, clock: clock)

        await waitUntil { statuses(first.heard).count == 1 }

        #expect(statuses(first.heard) == [[record("working")]])

        report("done", in: served)
        await waitUntil { statuses(first.heard).count == 2 }

        #expect(statuses(first.heard).last == [record("done", entered: ["done": 5000])])

        clock.set(6000)
        report("done", in: served)
        await waitUntil { statuses(first.heard).count == 3 }

        #expect(statuses(first.heard).last == [record("done", entered: ["done": 5000])])

        clock.set(7000)

        let second = try watch(served, clock: clock)

        await waitUntil { statuses(second.heard).count == 1 }

        #expect(statuses(second.heard) == [[record("done")]])

        report("idle", in: served)
        await waitUntil { statuses(second.heard).count == 2 && statuses(first.heard).count == 4 }

        #expect(statuses(second.heard).last == [record("idle", entered: ["idle": 7000])])
        #expect(statuses(first.heard).last == [record("idle", entered: ["done": 5000, "idle": 7000])])

        // The holder itself said no time, all along: of nothing at first, then of
        // each of the four reports.
        await waitUntil { statuses(probe).count == 5 }

        #expect(statuses(probe).allSatisfy { $0.allSatisfy(\.entered.isEmpty) })
        #expect(statuses(probe).count == 5)

        first.watch.cancel()
        second.watch.cancel()
        probe.close()

        await end(served)
    }

    /// A watch whose own clock says no moment hands a change on without a time, and
    /// takes the time of the next one it can.
    @Test func watchWhoseClockSaysNoMomentHandsAChangeOnWithoutATime() async throws {
        let served = try serve()
        let clock = FakeWallClock()
        let watching = try watch(served, clock: clock)

        await waitUntil { statuses(watching.heard).count == 1 }

        report("working", in: served)
        await waitUntil { statuses(watching.heard).count == 2 }

        #expect(statuses(watching.heard) == [[], [record("working")]])

        clock.set(8000)
        report("blocked", in: served)
        await waitUntil { statuses(watching.heard).count == 3 }

        #expect(statuses(watching.heard).last == [record("blocked", entered: ["blocked": 8000])])

        watching.watch.cancel()

        await end(served)
    }
}

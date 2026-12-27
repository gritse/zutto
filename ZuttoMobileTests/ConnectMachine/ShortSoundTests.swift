//
//  ShortSoundTests.swift
//  ZuttoMobileTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoMobile

/// A sound that nobody waits for, also when the system's audio does not answer.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ShortSoundTests {
    /// Plays nothing, and keeps whoever prepares it waiting until it is let go.
    private final class HeldPlayer: SoundPlaying {
        struct Log: Equatable {
            var calls: [String] = []
            var wasOnTheMainThread = false
        }

        private let log = Mutex(Log())
        private let gate = DispatchSemaphore(value: 0)

        var said: Log {
            log.withLock { $0 }
        }

        func letGo() {
            gate.signal()
        }

        func prepare() -> Bool {
            note("prepare")
            gate.wait()

            return true
        }

        func start() -> Bool {
            note("start")

            return true
        }

        func stop() {
            note("stop")
        }

        private func note(_ call: String) {
            log.withLock {
                $0.calls.append(call)
                $0.wasOnTheMainThread = $0.wasOnTheMainThread || Thread.isMainThread
            }
        }
    }

    @Test func soundThatIsReadyInTimeIsHeardAndNothingOfItIsOnTheMainThread() async {
        let player = HeldPlayer()
        let sound = ShortSound(limit: .seconds(60)) { player }

        player.letGo()
        sound.play()

        #expect(await eventually { !sound.isUnderWay })
        #expect(player.said == HeldPlayer.Log(calls: ["prepare", "start"]))
    }

    /// `play` returning at all is the test: on the main thread it would hang here.
    @Test func soundThatHangsHoldsNobodyUpAndIsNotHeardLate() async {
        let player = HeldPlayer()
        let sound = ShortSound(limit: .milliseconds(10)) { player }

        sound.play()

        #expect(await eventually { player.said.calls == ["prepare"] })

        // Another one would hang beside it.
        sound.play()

        #expect(sound.isUnderWay)

        try? await Task.sleep(for: .milliseconds(100))
        player.letGo()

        #expect(await eventually { !sound.isUnderWay })
        #expect(player.said == HeldPlayer.Log(calls: ["prepare"]))
    }

    /// Plays nothing, and says on which thread it went.
    private final class PassingPlayer: SoundPlaying {
        let onGone: @Sendable (_ wasOnTheMainThread: Bool) -> Void

        init(onGone: @escaping @Sendable (Bool) -> Void) {
            self.onGone = onGone
        }

        deinit {
            onGone(Thread.isMainThread)
        }

        func prepare() -> Bool { true }
        func start() -> Bool { true }
        func stop() {}
    }

    /// Letting go of a player can wait for the system as starting one does.
    @Test func thePlayerBeforeGoesOnTheSoundsThreadAndNotSooner() async {
        let gone = Went()

        let sound = ShortSound(limit: .seconds(60)) {
            PassingPlayer { gone.note($0) }
        }

        sound.play()

        #expect(await eventually { !sound.isUnderWay })
        #expect(gone.threads.isEmpty)

        sound.play()

        #expect(await eventually { !sound.isUnderWay })
        #expect(gone.threads == [false])
    }

    /// For each player that went, whether that was on the main thread.
    private final class Went: Sendable {
        private let said = Mutex<[Bool]>([])

        var threads: [Bool] {
            said.withLock { $0 }
        }

        func note(_ wasOnTheMainThread: Bool) {
            said.withLock { $0.append(wasOnTheMainThread) }
        }
    }

    @Test func theChimesFileIsInTheApp() {
        #expect(MachineAddedSound.file != nil)
    }
}

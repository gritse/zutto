//
//  DaemonReadiness+Passing.swift
//  Hangar
//

// One finding out at a time: whoever asks while one is under way waits for it.

extension DaemonReadiness {
    /// Finds out where the daemon stands. One finding out runs at a time, and
    /// whoever asks meanwhile waits for it. One that only looked decides nothing
    /// for a session, which then looks into it itself: but when the look gave the
    /// daemon its time to answer, the session that waited behind it does not give
    /// it that time again.
    func pass(isForASession: Bool) async {
        var hasWaited = false

        while let running = passUnderWay {
            hasWaited = await running.task.value

            if running.isForASession || !isForASession {
                return
            }
        }

        let task = Task {
            let hasWaited = await decide(isForASession: isForASession, hasWaited: hasWaited)

            // Before anybody goes on: whoever asks from here on starts a pass
            // of their own.
            passUnderWay = nil

            return hasWaited
        }

        passUnderWay = (task, isForASession)

        _ = await task.value
    }
}

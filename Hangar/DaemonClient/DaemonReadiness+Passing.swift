//
//  DaemonReadiness+Passing.swift
//  Hangar
//

// One finding out at a time: whoever asks while one is under way waits for it.

extension DaemonReadiness {
    /// Finds out where the daemon stands. One finding out runs at a time, and
    /// whoever asks meanwhile waits for it. One that only looked decides nothing
    /// for a Retry, which then looks into it itself: but when the look gave the
    /// daemon its time to answer, the Retry that waited behind it does not give it
    /// that time again.
    func pass(isRetried: Bool) async {
        var hasWaited = false

        while let running = passUnderWay {
            hasWaited = await running.task.value

            if running.isRetried || !isRetried {
                return
            }
        }

        let task = Task {
            let hasWaited = await decide(isRetried: isRetried, hasWaited: hasWaited)

            // Before anybody goes on: whoever asks from here on starts a pass
            // of their own.
            passUnderWay = nil

            return hasWaited
        }

        passUnderWay = (task, isRetried)

        _ = await task.value
    }
}

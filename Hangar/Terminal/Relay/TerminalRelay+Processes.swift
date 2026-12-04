//
//  TerminalRelay+Processes.swift
//  Hangar
//

// What the shell is to the system, its process and what has the foreground of its
// terminal, as the relay tells it to the window: when it looks, and what it tells.
//
// It looks with each piece of news of the shell (`RelayInput.isNewsOfTheShell`), in the
// task that takes the inputs, so a change is told at its place in the output.
//
// News is not enough. A shell echoes the Return that enters a command before it starts
// the program, a program can start or end without printing, as the second of
// `sleep 1; sleep 100` does, and a shell that was just started may not have its pty
// yet. So the relay also looks by itself: a tenth of a second after the shell last
// started or printed, whenever that is, then after gaps that double, and once they have
// grown to a few seconds, at that pace for as long as a shell runs. A program that
// starts some time after the shell went quiet is so noticed within about that time
// again, and none goes unnoticed for longer than the last gap. Each look is one
// question to the pty, and the window is told only what changed.
//
// One task waits for the next look. News of the shell while it waits for a look that
// is further off than a tenth of a second replaces it with one that waits that long.

extension TerminalRelay {
    /// Takes what the shell is to the system now.
    ///
    /// - Parameter forAWindowThatConnected: Whether a window just connected. It is
    ///   told also what the window before it was last told: it was told nothing.
    /// - Returns: The news of it for the window, when it is not what the window was
    ///   last told, or the window is another one.
    func noteProcesses(_ processes: ShellProcesses?, forAWindowThatConnected: Bool = false) -> RelayOutput? {
        guard !forAWindowThatConnected else {
            toldProcesses = processes

            return .windowConnected(processes)
        }

        guard processes != toldProcesses else {
            return nil
        }

        toldProcesses = processes

        return .processesChanged(processes)
    }

    /// Takes whether a window is connected, when the input says that it changed. With
    /// no window the looks stop: the task that waits for the next one is ended, and
    /// a look that is in the inbox already is not taken.
    func noteConnection(_ input: RelayInput) {
        switch input {
        case .windowConnected:
            isWindowConnected = true

        case .windowDisconnected:
            isWindowConnected = false

            looking?.cancel()
            looking = nil
            nextLook = nil
            lastNews = nil

        default:
            break
        }
    }

    /// The gaps between the looks the relay takes by itself, counted from the
    /// shell's last news: 0.1 s, then twice the gap before, up to 6.4 s, which is
    /// then kept. Seven looks in the first thirteen seconds, and one every 6.4 s after.
    nonisolated static let usualLookGaps: [Duration] = [100, 200, 400, 800, 1600, 3200, 6400].map { .milliseconds($0) }

    /// Decides, with an input the shell was looked at for, whether it is looked at
    /// again without news.
    ///
    /// - Parameters:
    ///   - input: What the shell was looked at for.
    ///   - isRunning: Whether a shell was found.
    ///   - inbox: Where a look that is due is put, to be taken in its turn.
    func keepLooking(after input: RelayInput, isRunning: Bool, _ inbox: RelayInbox) {
        // No shell, nothing to look at, until one starts.
        guard isRunning else {
            lastNews = nil

            return
        }

        // What the shell did starts the looks over, and so does a window that
        // connects: they had stopped. A look the relay took by itself leaves them
        // where they are.
        switch input {
        case .shellStarted, .shellPrinted, .windowConnected:
            break

        default:
            return
        }

        guard let firstGap = lookGaps.first else {
            return
        }

        let news = ContinuousClock.now
        let wanted = news + firstGap

        lastNews = news

        // A task that wakes in time finds the news and counts from it. While the
        // shell prints without a pause that is always so, and nothing is started.
        if looking != nil, let nextLook, nextLook <= wanted {
            return
        }

        // The task sleeps towards a look that is further off than the first one
        // after this news, by up to the longest gap: at a prompt that sat idle, the
        // program just entered would be noticed seconds late. It is replaced.
        looking?.cancel()

        lookRound += 1
        nextLook = wanted

        looking = Task { [round = lookRound] in
            await lookAgain(inbox)

            // A task that was replaced leaves alone what belongs to the one after it.
            if lookRound == round {
                looking = nil
                nextLook = nil
            }
        }
    }

    /// Has the shell looked at, at the gaps of `lookGaps` after its last news, until
    /// there is no shell any more, the relay ended, or another task took over. News
    /// meanwhile starts the gaps over. A look is put into the inbox and taken in its
    /// turn, in order with the output.
    private func lookAgain(_ inbox: RelayInbox) async {
        var counted: ContinuousClock.Instant?
        var looks = 0
        var due = ContinuousClock.now
        var tolerance: Duration?

        while !Task.isCancelled, let news = lastNews {
            if news != counted {
                counted = news
                looks = 0
                due = news + lookGaps[0]
                tolerance = Self.lookTolerance(for: lookGaps[0])
                nextLook = due
            }

            guard ContinuousClock.now >= due else {
                do {
                    try await Task.sleep(until: due, tolerance: tolerance, clock: .continuous)
                } catch {
                    return
                }

                continue
            }

            inbox.put(.lookAtShell)

            looks += 1

            let gap = lookGaps[min(looks, lookGaps.count - 1)]

            due = .now + gap
            tolerance = Self.lookTolerance(for: gap)
            nextLook = due
        }
    }

    /// From this gap on, a look may come late by a part of its gap.
    nonisolated static let longLookGap = Duration.milliseconds(1600)

    /// How late the look after a gap may come: by an eighth of a long gap, and not at
    /// all after a short one. With many session processes that each look at their
    /// shell every few seconds for good, the system can so wake several at once. A
    /// short gap follows what the shell just did, where a late look shows as a late
    /// answer.
    nonisolated static func lookTolerance(for gap: Duration) -> Duration? {
        guard gap >= longLookGap else {
            return nil
        }

        return gap / 8
    }
}

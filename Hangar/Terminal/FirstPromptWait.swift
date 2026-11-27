//
//  FirstPromptWait.swift
//  Hangar
//

/// Waits for a shell that was just started to show its first prompt, and then runs a
/// piece of work once.
///
/// A shell does not say when it is ready. It is taken to be at its prompt when it has
/// printed something and then nothing more for a while: the prompt is the last thing it
/// prints. A shell that prints nothing at all gets its turn after a longer while anyway.
///
/// The wait knows nothing about terminals. It is told when the shell printed, and what
/// to do in the end.
final class FirstPromptWait {
    private let quietTime: Duration
    private let lastChance: Duration

    /// What runs when the prompt is taken to be there. Nil while nothing is waited for.
    private var work: (() -> Void)?

    /// Runs out when the shell has printed nothing more for the quiet time.
    private var quiet: Task<Void, Never>?

    /// Runs out at the last chance, whatever the shell printed.
    private var deadline: Task<Void, Never>?

    /// - Parameters:
    ///   - quietTime: How long the shell has to print nothing, after it printed
    ///     something, to be taken to be at its prompt.
    ///   - lastChance: How long after the start of the wait the work runs at the latest.
    init(quietTime: Duration = .milliseconds(400), lastChance: Duration = .seconds(5)) {
        self.quietTime = quietTime
        self.lastChance = lastChance
    }

    var isWaiting: Bool {
        work != nil
    }

    /// Starts the wait. `work` runs once: when the shell has gone quiet after printing,
    /// or at the last chance. A wait that was already going on is replaced, and its work
    /// never runs.
    func start(_ work: @escaping () -> Void) {
        cancel()

        self.work = work
        deadline = finish(after: lastChance)
    }

    /// The shell printed something. Each time pushes back the moment at which it is
    /// taken to have gone quiet. Without a wait going on, it changes nothing.
    func shellPrinted() {
        guard isWaiting else {
            return
        }

        quiet?.cancel()
        quiet = finish(after: quietTime)
    }

    /// Ends the wait without running its work.
    func cancel() {
        quiet?.cancel()
        deadline?.cancel()

        quiet = nil
        deadline = nil
        work = nil
    }

    private func finish(after delay: Duration) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: delay)

            // Cancelled: the shell printed again, or the wait is over.
            guard !Task.isCancelled else {
                return
            }

            self?.finish()
        }
    }

    private func finish() {
        let work = work

        cancel()
        work?()
    }
}

//
//  TabReattaching.swift
//  Zutto
//

/// The driver of the window's tabs that attach again a moment later: one whose holder
/// did not listen yet, or whose connection went (`TabsEffect.reattachLater`, then
/// `WorkspacesAction.reattachDue`). The reducer decides which tab and what it does
/// then; this only waits, on what `RetryTiming` says, as the driver of the machines'
/// agents does (`CatalogRetrying`).
final class TabReattaching {
    var onDue: (WorkspaceTab.ID) -> Void = { _ in }

    /// How long a tab waits before it attaches again to a holder that did not listen
    /// yet.
    static let usualWait = Duration.milliseconds(250)

    private let timing: any RetryTiming
    private let wait: Duration

    /// The wait under way for each tab that attaches again.
    private var reattaching: [WorkspaceTab.ID: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - timing: What the waits go by.
    ///   - wait: How long a tab waits. Tests shorten it.
    init(timing: any RetryTiming, wait: Duration = TabReattaching.usualWait) {
        self.timing = timing
        self.wait = wait
    }

    /// Attaches a tab again after the wait. A wait under way for it is given up.
    func reattachLater(_ tab: WorkspaceTab.ID) {
        reattaching[tab]?.cancel()
        reattaching[tab] = Task { [timing, wait] in
            guard (try? await timing.sleep(for: wait)) != nil, !Task.isCancelled else {
                return
            }

            reattaching[tab] = nil
            onDue(tab)
        }
    }

    /// How many tabs wait to attach again.
    var count: Int {
        reattaching.count
    }
}

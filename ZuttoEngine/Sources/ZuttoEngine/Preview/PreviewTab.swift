//
//  PreviewTab.swift
//  ZuttoEngine
//

/// A tab of a made-up workspace.
public nonisolated struct PreviewTab: Sendable {
    let label: String
    let isNamed: Bool
    let signal: TabSignal?
    let since: Duration?
    let runsClaudeCode: Bool
    let ended: WorkspaceTab.Ending?
    let running: WorkspaceTab.Running
    let directory: String?

    /// What answers in it in the app's demo; `nil` in a preview, whose tabs show a recorded screen.
    var demo: DemoTab?

    /// - Parameters:
    ///   - label: What the tab is called: the title its program set, or with `named` the name the person gave it,
    ///     which `WorkspaceTab.name` then says too.
    ///   - signal: What its program reports, or `nil` for a program that reports nothing, as a plain shell. A tab
    ///     that runs Claude Code always reports: it is `.idle` there.
    ///   - since: How long ago what the signal says began, for `WorkspaceTab.signalSince`; `nil` for a machine
    ///     that says no times.
    ///   - runsClaudeCode: Whether the program that reports says it is Claude Code. Its terminal then shows Claude
    ///     Code's screen, and a shell otherwise.
    ///   - ended: Why its session ended, for a tab that is `.ended`; `nil` for one that runs.
    ///   - running: What closing it would end.
    ///   - directory: Where its shell is.
    public init(
        _ label: String,
        named: Bool = false,
        signal: TabSignal? = nil,
        since: Duration? = nil,
        runsClaudeCode: Bool = false,
        ended: WorkspaceTab.Ending? = nil,
        running: WorkspaceTab.Running = .prompt,
        directory: String? = nil
    ) {
        self.label = label
        isNamed = named
        self.signal = signal
        self.since = since
        self.runsClaudeCode = runsClaudeCode
        self.ended = ended
        self.running = running
        self.directory = directory
    }
}

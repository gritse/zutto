//
//  ProgramActivity+Saved.swift
//  Hangar
//

// The outcome of a program that the person had seen, as it is kept between launches
// with the session of its tab. Only what a program can end at is kept: that it
// finished, or failed. Nothing else is "seen" in a way that outlasts a launch.

nonisolated extension ProgramActivity {
    /// The name the outcome is saved under, or `nil` for an activity that is none.
    var savedOutcome: String? {
        switch self {
        case .done: "done"
        case .failed: "failed"
        case .idle, .working, .blocked: nil
        }
    }

    /// The outcome saved under a name, or `nil` for a name this version does not know.
    init?(savedOutcome: String) {
        switch savedOutcome {
        case "done": self = .done
        case "failed": self = .failed
        default: return nil
        }
    }
}

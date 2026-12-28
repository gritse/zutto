//
//  DemoTab.swift
//  ZuttoEngine
//

/// What answers in a tab of the app's demo.
nonisolated enum DemoTab: Sendable {
    /// A shell, with what was run in it before.
    case shell([DemoRow] = [])

    /// A shell with a program in front that writes what it wrote, and ends with Control-C.
    case running([DemoRow])

    /// An assistant that answers a message, with what was said before.
    case assistant([DemoAssistant.Said])
}

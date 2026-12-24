//
//  Waiting.swift
//  Zutto
//

import ZuttoSSH

/// Waits until something holds, looking every few milliseconds.
///
/// - Returns: Whether it held within the limit.
func eventually(within limit: Duration = .seconds(5), _ holds: @Sendable () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit

    while !holds() {
        if ContinuousClock.now >= end {
            return false
        }

        try? await Task.sleep(for: .milliseconds(5))
    }

    return true
}

/// Tries something that takes its time until it works, a little later each time.
///
/// - Returns: Whether it worked within the limit.
func eventuallyWorks(within limit: Duration = .seconds(5), _ works: () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit

    while await !works() {
        if ContinuousClock.now >= end {
            return false
        }

        try? await Task.sleep(for: .milliseconds(50))
    }

    return true
}

/// Everything a program prints until its output ends.
func output(of program: any SSHProgram) async -> String {
    var bytes: [UInt8] = []

    for await chunk in program.received {
        bytes += chunk
    }

    return String(decoding: bytes, as: UTF8.self)
}

/// The events of a link until its end, which is the last.
func events(of link: any SSHLink) async -> [SSHLinkEvent] {
    var events: [SSHLinkEvent] = []

    for await event in link.events {
        events.append(event)
    }

    return events
}

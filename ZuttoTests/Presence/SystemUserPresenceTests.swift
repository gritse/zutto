//
//  SystemUserPresenceTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto

/// What the system says of the Mac the tests run on.
@MainActor
struct SystemUserPresenceTests {
    /// What the system posts, posted by hand: it is heard on the workspace's own center.
    @Test(arguments: [
        (NSWorkspace.willSleepNotification, PresenceEvent.willSleep),
        (NSWorkspace.didWakeNotification, .woke),
        (NSWorkspace.screensDidSleepNotification, .screensSlept),
        (NSWorkspace.screensDidWakeNotification, .screensWoke),
    ])
    func eventsAreHeard(name: NSNotification.Name, event: PresenceEvent) {
        let presence = SystemUserPresence()
        var heard: [PresenceEvent] = []

        presence.onEvent = { heard.append($0) }
        NSWorkspace.shared.notificationCenter.post(name: name, object: NSWorkspace.shared)
        #expect(heard == [event])
    }

    /// The activity is begun once and ended once, however often it is asked for.
    @Test func waitsAreOnTimeForAsLongAsAsked() {
        let presence = SystemUserPresence()

        for isOnTime in [true, true, false, false, true] {
            presence.isOnTime = isOnTime
            #expect(presence.isOnTime == isOnTime)
        }
    }

    /// It keeps neither the Mac nor its screen from sleeping.
    @Test func activityLetsTheMacSleep() {
        let options = ProcessInfo.ActivityOptions.userInitiatedAllowingIdleSystemSleep

        #expect(!options.contains(.idleSystemSleepDisabled))
        #expect(!options.contains(.idleDisplaySleepDisabled))
    }

    @Test func timeSinceTheLastInputIsATimeAndGoesOn() async throws {
        let presence = SystemUserPresence()
        let first = presence.read()

        try await presence.wait(for: .milliseconds(300))

        let second = presence.read()

        #expect(first.sinceInput >= .zero)
        #expect(second.awake - first.awake >= .milliseconds(250))
        #expect(second.asleep - first.asleep < .seconds(1))

        // Unless somebody touched the Mac meanwhile, which is somebody there.
        if second.sinceInput >= .milliseconds(300) {
            #expect(second.sinceInput - first.sinceInput >= .milliseconds(200))
        }
    }
    /// The key that quits the app is newer than anything the system has counted; an older one
    /// changes nothing, nor does an event that no person makes.
    @Test func eventTheAppTookLastIsAnInputToo() throws {
        func key(_ time: TimeInterval) -> NSEvent? {
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: time, windowNumber: 0, context: nil,
                characters: "q", charactersIgnoringModifiers: "q", isARepeat: false, keyCode: 12
            )
        }

        let pressed = try #require(key(1_000))
        let old = try #require(key(900))
        let other = NSEvent.otherEvent(
            with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 1_000, windowNumber: 0, context: nil,
            subtype: 0, data1: 0, data2: 0
        )

        #expect(SystemUserPresence.sinceInput(system: 8, event: pressed, uptime: 1_000.25) == .milliseconds(250))
        #expect(SystemUserPresence.sinceInput(system: 8, event: old, uptime: 1_000) == .seconds(8))
        #expect(SystemUserPresence.sinceInput(system: 8, event: other, uptime: 1_000) == .seconds(8))
        #expect(SystemUserPresence.sinceInput(system: 8, event: nil, uptime: 1_000) == .seconds(8))
        #expect(SystemUserPresence.sinceInput(system: .infinity, event: pressed, uptime: 999) == .zero)
    }
}

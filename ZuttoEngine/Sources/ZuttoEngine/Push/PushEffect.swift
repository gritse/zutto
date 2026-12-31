//
//  PushEffect.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

/// The side effects of telling this phone of its machines.
nonisolated enum PushEffect: Equatable, Sendable {
    case readFile
    case writeFile(PushFile)
    case readKeys
    case writeKeys(PushShared)

    /// Make what is random. The answer, `made`, comes before anything else happens.
    case make(PushMaking)

    /// Ask the person whether the app may show notifications, or only look.
    case askPermission
    case lookAtPermission

    case askForToken
    case giveUpToken

    /// Take away the app's notifications that are still shown.
    case takeNoticesAway

    /// Tell the server of this phone, or that it is no more. One at a time.
    case register(PushRegistration, PushShared.Device)
    case end(PushShared.Device)

    /// Wait before the next request, in place of any other such wait.
    case wait(Int, Duration)

    /// Wait for Apple's answer.
    case waitForToken(Int, Duration)

    /// Say when it was that a machine's agent took this phone (`PushAction.told`).
    case noteTold(phone: UUID, mark: String, rules: String?)

    /// Take the notification of this name away, if it is still there.
    case takeNoticeAway(String)

    /// Have what the app knows be in the numbers it shares with the extension, and the sum on
    /// its icon.
    case count(PushNumbers)

    /// Wait for a message the person asked for.
    case waitForTest(Machine.ID, number: Int, Duration)

    /// Say when it was that a machine's agent said this (`PushAction.unknownAddress`).
    case noteUnknownAddress(Machine.ID, at: Int)

    /// Wait before the agents hear again what this app says of itself, in place of any other
    /// such wait.
    case waitToSpeak(Int, Duration)

    /// Wait until the person looked at the tab on the screen, by the number of the glance, in place
    /// of any other such wait.
    case waitForALook(Int, Duration)

    /// Wait before a registration, by its id, is ended once more.
    case waitToEndAgain(UUID, Duration)
}

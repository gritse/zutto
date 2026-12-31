//
//  PushAction.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol
internal import ZuttoPush

/// Everything that can happen to what tells this phone of its machines. Times are in
/// milliseconds since 1970, by the phone's clock.
nonisolated enum PushAction: Equatable, Sendable {
    /// `push.json` was read, and what app and extension share.
    case fileRead(Kept<PushFile>)
    case keysRead(Kept<PushShared>)

    /// Each was written, or was not.
    case fileWritten(succeeded: Bool)
    case keysWritten(succeeded: Bool)

    /// The person wants to be told, or no more.
    case turn(on: Bool)

    /// Of which states of a program.
    case tell(of: [String])

    /// By which rules; `nil`: the usual ones.
    case rules(CatalogPushRules?)

    /// They want to read what a machine wrote down of why phones were told.
    case readLog(Machine.ID)

    /// They have it before them no more.
    case leftLog(Machine.ID)

    /// What the system says the person allows, after they were asked or by itself.
    case permission(PushPermission, at: Int)

    /// Apple's token as hex, or that it gives none now.
    case token(String?)

    /// Apple had time enough to answer, by the number of the question.
    case tokenWaited(Int)

    /// What was asked for was made.
    case made(PushMade)

    /// What the server answered to the one request that is under way.
    case answered(PushServerAnswer, at: Int)

    /// A wait before the next request is over, by its number.
    case waited(Int)

    /// A registration that was ended may be ended once more, by its id.
    case endAgain(UUID)

    /// The agents are to hear again what this app says of itself, by the number of the wait.
    case speak(Int)

    /// The tab on the screen was there for so long that the person looked at it, by the number of
    /// the glance.
    case looked(Int)

    /// Whether there is no network at all.
    case offline(Bool)

    /// How many tabs need the person on each machine that is connected.
    case counted([Machine.ID: Int])

    /// A machine's agent took this phone, by the phone's id for it, and what tells that word
    /// from others.
    case told(phone: UUID, mark: String, rules: String?, at: Int)

    /// The person wants a message of a machine, to see that one arrives.
    case test(Machine.ID)

    /// It arrived, or its time is over.
    case testArrived(Machine.ID)
    case testOver(Machine.ID, number: Int)

    /// The person tapped a notification, and a screen shows what it leads to.
    case tapped(PushTap)
    case showedTarget

    /// Whether a sheet is over the app's screens.
    case covered(Bool)

    /// A machine's agent says that the server did not know this phone's address when it
    /// last had a message for it, by the machine's clock; and the moment it said so.
    case unknownAddress(Machine.ID, at: Int, now: ContinuousClock.Instant)
}

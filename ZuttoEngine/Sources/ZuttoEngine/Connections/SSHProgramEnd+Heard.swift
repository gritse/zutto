//
//  SSHProgramEnd+Heard.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension SSHProgramEnd {
    /// Whether the machine said that the program is over: with a status, by a signal,
    /// or by closing its channel. Such a program reads nothing more. One that was
    /// closed here and of which nothing came in time, and one that was cut off, may
    /// still be handed what it was sent.
    var isTheMachinesWord: Bool {
        switch self {
        case .exited, .signalled, .noStatus: true
        case .cutOff, .closedHere, .notYet: false
        }
    }
}

//
//  PushNumbers.swift
//  ZuttoEngine
//

internal import Foundation

/// What the app knows of the number on its icon: how many tabs need the person on each machine
/// it is connected to, and which machines there are. What it does not know is as the last
/// message of a machine said (`PushWaiting`).
nonisolated struct PushNumbers: Equatable, Sendable {
    /// By the phone's ids for the machines.
    var known: [UUID: Int] = [:]
    var phones: [UUID] = []
}

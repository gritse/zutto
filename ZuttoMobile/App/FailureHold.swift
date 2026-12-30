//
//  FailureHold.swift
//  Zutto
//

import Foundation
import Observation
import ZuttoEngine

/// What is open over the screens and would be closed by a notice, with what was typed in it:
/// the system closes a sheet for an alert that comes from below it. A change that fails
/// meanwhile, which can be minutes after it was made, is said once nothing is open.
@Observable
final class FailureHold {
    private var holders: Set<UUID> = []

    func begin(_ holder: UUID) {
        holders.insert(holder)
    }

    func end(_ holder: UUID) {
        holders.remove(holder)
    }

    /// Whether something is open that a notice has to wait for.
    var isHeld: Bool {
        !holders.isEmpty
    }

    /// What is said of the changes that failed: nothing while something is open. The engine
    /// keeps them until they are put away.
    func shown(_ failed: FailedChanges?) -> FailedChanges? {
        isHeld ? nil : failed
    }
}

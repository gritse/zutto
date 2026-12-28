//
//  AwakeWhileSending.swift
//  Zutto
//

import Observation
import UIKit
import ZuttoEngine

/// Keeps the phone from locking itself while files are on their way: that is leaving the app,
/// and the message fails. It is allowed to again as soon as the last one is over, however it
/// ended.
///
/// It is no view's work: a view may be left out when much changes at once, and the phone would
/// stay awake for good.
@MainActor
enum AwakeWhileSending {
    /// Follows the messages until the task ends.
    ///
    /// - Parameter keep: Has the phone stay awake, or not any more.
    static func follow(_ messages: Messages, keep: (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 }) async {
        for await isSending in Observations({ messages.isSending }) {
            keep(isSending)
        }

        // Nobody would say it later.
        keep(false)
    }
}

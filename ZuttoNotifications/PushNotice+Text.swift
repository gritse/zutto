//
//  PushNotice+Text.swift
//  ZuttoNotifications
//

import Foundation
import UserNotifications
import ZuttoPush

extension PushNotice {
    /// What a notification is called: the tab, or the machine where no tab is meant.
    var title: String {
        sentence == .test ? machine : tab ?? String(localized: "A tab", comment: "In place of the name of a tab that has none.")
    }

    /// Where the tab is.
    var subtitle: String {
        guard sentence != .test else {
            return ""
        }

        return [workspace, machine].compactMap(\.self).joined(separator: " · ")
    }

    var text: String {
        switch sentence {
        case .needsYou(others: 0): String(localized: "Needs you.")
        case .needsYou(others: 1): String(localized: "Needs you. 1 more tab there does, too.")
        case .needsYou(let others): String(localized: "Needs you. \(others) more tabs there do, too.")
        case .failed: String(localized: "Failed.")
        case .finished: String(localized: "Finished.")
        case .news: String(localized: "There is news.")
        case .test: String(localized: "Notifications from this machine arrive.")
        }
    }
}

extension UNMutableNotificationContent {
    /// Has the notification say what was decided. The text it came with stays wherever there
    /// is nothing better: the system shows none without one.
    func show(_ showing: PushShowing) {
        switch showing {
        case .notice(let notice):
            title = notice.title
            subtitle = notice.subtitle
            body = notice.text
            threadIdentifier = notice.thread
            sound = notice.hasSound ? .default : nil

            if notice.sentence != .test {
                categoryIdentifier = PushNotice.category
            }

            if let number = notice.badge {
                badge = number as NSNumber
            }

        case .asItCame(hasSound: true):
            break

        case .asItCame(hasSound: false):
            sound = nil
        }
    }
}

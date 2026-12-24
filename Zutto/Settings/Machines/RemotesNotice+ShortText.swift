//
//  RemotesNotice+ShortText.swift
//  Zutto
//

import Foundation

nonisolated extension RemotesNotice {
    /// What is wrong with the file, in one short line. The whole of it is `RemotesNoticeView`.
    var shortText: String {
        if failure != nil {
            return String(localized: "remotes.json can’t be read")
        }

        return ignored.count == 1
            ? String(localized: "remotes.json has 1 problem")
            : String(localized: "remotes.json has \(ignored.count) problems")
    }
}

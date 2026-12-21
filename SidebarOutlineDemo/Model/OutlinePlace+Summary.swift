//
//  OutlinePlace+Summary.swift
//  SidebarOutlineDemo
//

import SidebarOutline

nonisolated extension OutlinePlace<String> {
    /// The place in words, for the log.
    var summary: String {
        switch self {
        case .on(let id):
            "onto \(id)"

        case .between(let parent, let before):
            "into \(parent ?? "the root") " + (before.map { "before \($0)" } ?? "at the end")
        }
    }
}

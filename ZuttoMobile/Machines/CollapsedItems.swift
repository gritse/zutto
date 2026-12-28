//
//  CollapsedItems.swift
//  Zutto
//

import SwiftUI

/// The machines and folders the person collapsed in the list, by their ids; every other one is expanded.
struct CollapsedItems: RawRepresentable, Equatable {
    /// What it is kept under with the scene. A UI test that starts the app again has a key of its own, as for the
    /// open tab (`OpenTab`).
    static let key = "collapsed " + OpenTab.key

    private var ids: Set<String> = []

    init() {}

    /// The ids, a line each.
    init(rawValue: String) {
        ids = Set(rawValue.split(separator: "\n").map(String.init))
    }

    var rawValue: String {
        ids.sorted().joined(separator: "\n")
    }

    subscript(isExpanded id: String) -> Bool {
        get { !ids.contains(id) }

        set {
            if newValue {
                ids.remove(id)
            } else {
                ids.insert(id)
            }
        }
    }
}

extension Binding<CollapsedItems> {
    /// Whether one of them is expanded.
    func isExpanded(_ id: String) -> Binding<Bool> {
        self[dynamicMember: \.[isExpanded: id]]
    }
}

extension EnvironmentValues {
    /// What is collapsed in the list the rows are in.
    @Entry var collapsedItems: Binding<CollapsedItems> = .constant(CollapsedItems())
}

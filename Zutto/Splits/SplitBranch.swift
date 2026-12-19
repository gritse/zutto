//
//  SplitBranch.swift
//  Zutto
//

/// Which node of a split the way to a node of its layout takes at each step: a list
/// of these, from the root, names one node.
nonisolated enum SplitBranch: Hashable, Sendable {
    case first
    case second
}

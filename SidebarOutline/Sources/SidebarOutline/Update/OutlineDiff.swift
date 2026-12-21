//
//  OutlineDiff.swift
//  SidebarOutline
//

/// The steps that make one tree another: which items go, come and move. An item that is in
/// both is never taken away and added again, whatever happens to what it is under, so that
/// its row stays the same view.
nonisolated enum OutlineDiff {
    static func steps<ID>(from old: OutlineTree<ID>, to new: OutlineTree<ID>) -> [OutlineStep<ID>] {
        var tree = old
        var steps: [OutlineStep<ID>] = []

        func take(_ step: OutlineStep<ID>) {
            tree.take(step)
            steps.append(step)
        }

        // What goes with everything under it goes first.
        for id in old.everything where !new.contains(id) && tree.contains(id) {
            if !tree.everything(under: id).contains(where: new.contains) {
                take(.remove(id))
            }
        }

        // Then what stays and what comes, from the top down, so that a parent is in its
        // place before its children are put under it.
        for parent in [nil] + new.everything.map(Optional.some) {
            let target = new.children(of: parent)

            if tree.children(of: parent) == target {
                continue
            }

            let staying = staying(tree.children(of: parent), in: target)
            var previous: ID?

            for id in target {
                defer {
                    previous = id
                }

                if staying.contains(id) {
                    continue
                }

                // Right after the one before it, counted without the item itself.
                let siblings = tree.children(of: parent).filter { $0 != id }
                let index = previous.flatMap(siblings.firstIndex).map { $0 + 1 } ?? 0

                take(tree.contains(id) ? .move(id, to: index, under: parent) : .insert(id, at: index, under: parent))
            }
        }

        // What goes and had something under it that stays, which has left it by now.
        for id in old.everything where !new.contains(id) && tree.contains(id) {
            take(.remove(id))
        }

        return steps
    }

    /// The most items of a list that can stay where they are while it becomes another
    /// one: the longest run of them, with gaps, that stands in the same order in both.
    private static func staying<ID: Hashable>(_ items: [ID], in target: [ID]) -> Set<ID> {
        let places = Dictionary(uniqueKeysWithValues: target.enumerated().map { ($1, $0) })
        let kept = items.filter { places[$0] != nil }
        var runs: [[ID]] = []

        for id in kept {
            let before = runs.filter { places[$0[$0.count - 1], default: 0] < places[id, default: 0] }
            let longest = before.max { $0.count < $1.count } ?? []

            runs.append(longest + [id])
        }

        return Set(runs.max { $0.count < $1.count } ?? [])
    }
}

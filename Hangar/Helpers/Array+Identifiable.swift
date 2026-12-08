//
//  Array+Identifiable.swift
//  Hangar
//

// Operations shared by the ordered, selectable lists in the state: workspaces and tabs.

nonisolated extension Array where Element: Identifiable {
    /// Where the element with `id` is, or `nil` when the list has none.
    func firstIndex(id: Element.ID) -> Int? {
        firstIndex { $0.id == id }
    }

    /// The element with `id`, or `nil` when the list has none.
    ///
    /// Setting it replaces that element where it is, so that one of its properties can
    /// be changed with `list[id: id]?.name = name`. A list without the element stays as
    /// it is, and so does one whose element is set to `nil`: `remove(id:selection:recent:)`
    /// takes an element out.
    subscript(id id: Element.ID) -> Element? {
        get {
            first { $0.id == id }
        }
        set {
            guard let newValue, let index = firstIndex(id: id) else {
                return
            }

            self[index] = newValue
        }
    }

    /// Removes the element with `id` and returns what `selection` should be afterwards.
    ///
    /// The selection is unchanged unless it pointed at the removed element. In that case it
    /// returns to the element selected before it that is still in the list, the most
    /// recent first, and without one moves to the element that took the removed one's
    /// place, or to the last element.
    ///
    /// - Parameter recent: What was selected, the most recent first.
    mutating func remove(id: Element.ID, selection: Element.ID?, recent: [Element.ID] = []) -> Element.ID? {
        guard let index = firstIndex(id: id) else {
            return selection
        }

        remove(at: index)

        guard selection == id else {
            return selection
        }

        if let previous = recent.first(where: { $0 != id && self[id: $0] != nil }) {
            return previous
        }

        let neighbor = Swift.min(index, count - 1)

        return indices.contains(neighbor) ? self[neighbor].id : nil
    }

    /// Moves the elements with `ids` in front of the element with id `target`, keeping
    /// their relative order. They go to the end when `target` is `nil` or was itself moved.
    mutating func move(ids: [Element.ID], before target: Element.ID?) {
        let moving = Set(ids)
        let moved = filter { moving.contains($0.id) }

        guard !moved.isEmpty else {
            return
        }

        removeAll { moving.contains($0.id) }

        let index = firstIndex { $0.id == target } ?? endIndex

        insert(contentsOf: moved, at: index)
    }

    /// The ids of every element but the one with `id`, in order. None when `id` is not
    /// in the list.
    func ids(otherThan id: Element.ID) -> [Element.ID] {
        guard self[id: id] != nil else {
            return []
        }

        return map(\.id).filter { $0 != id }
    }

    /// The ids of the elements after the one with `id`, in order. None when it is the
    /// last one, or not in the list.
    func ids(after id: Element.ID) -> [Element.ID] {
        guard let index = firstIndex(id: id) else {
            return []
        }

        return self[(index + 1)...].map(\.id)
    }

    /// The id of the element `offset` places from the selected one, wrapping around at
    /// both ends. Without a selection it is the first element going forward and the last
    /// going back. An empty list has none.
    func id(steppingFrom selection: Element.ID?, by offset: Int) -> Element.ID? {
        guard !isEmpty else {
            return nil
        }

        guard let index = firstIndex(where: { $0.id == selection }) else {
            return offset < 0 ? last?.id : first?.id
        }

        let wrapped = ((index + offset) % count + count) % count

        return self[wrapped].id
    }
}

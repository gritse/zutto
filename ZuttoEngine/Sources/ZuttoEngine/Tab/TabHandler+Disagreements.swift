//
//  TabHandler+Disagreements.swift
//  ZuttoEngine
//

// For tests.

extension TabHandler {

    /// Where what the handler holds and the open tab's part of the state differ,
    /// each in a few words; nothing when they agree.
    ///
    /// - Parameter inputTaker: The attach that takes what is typed, as the whole
    ///   state has it.
    func disagreements(with state: TabState, inputTaker taker: Int?) -> [String] {
        var found: [String] = []
        let live = attaches.filter { !$0.value.isLetGo }.keys.sorted()
        let open = [state.open?.attach].compactMap { $0 }

        if live != open {
            found.append("the attaches not let go of are \(live), and the open tab has \(open)")
        }

        if (picture != nil) != (state.open?.hasPicture == true) {
            found.append("a picture is \(picture == nil ? "not " : "")there, and the state says \(state.open?.hasPicture == true)")
        }

        if inputTaker != taker {
            found.append("the attach that takes input is \(String(describing: inputTaker)), and the state says \(String(describing: taker))")
        }

        for (number, attach) in attaches {
            if attach.session.takesInput != (number == taker) {
                found.append("the session of attach \(number) takes input: \(attach.session.takesInput)")
            }

            if attach.isLetGo, picture != number {
                found.append("attach \(number) is kept, and is neither the open tab's nor the picture")
            }
        }

        if Set(verdicts.keys) != state.asked {
            found.append("the attaches whose end the machine is asked about are \(verdicts.keys.sorted()), and the state has \(state.asked.sorted())")
        }

        if Set(makers.keys) != Set(state.surfaces.map(\.id)) {
            found.append("the surfaces that brought a view maker are \(makers.keys.sorted()), and those in sight \(state.surfaces.map(\.id))")
        }

        return found.sorted()
    }
}

//
//  PreviewTelling.swift
//  ZuttoEngine
//

/// What the Zutto of a made-up machine does when it is to tell this phone what happens there.
nonisolated enum PreviewTelling: Sendable {
    case tells

    /// It is from before there was that.
    case isTooOld

    /// It takes it, and its last message went so, in an agent's word.
    case fails(String)
}

nonisolated extension PreviewMachine {
    func telling(_ telling: PreviewTelling) -> PreviewMachine {
        var machine = self

        machine.telling = telling

        return machine
    }
}

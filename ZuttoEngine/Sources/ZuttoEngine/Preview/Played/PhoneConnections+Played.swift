//
//  PhoneConnections+Played.swift
//  ZuttoEngine
//

#if DEBUG

extension PhoneConnections {
    /// The connection that is kept for a machine: for a made-up store, which tells
    /// it what its played machine's first answer came to.
    func connection(of machine: Machine.ID) -> PhoneConnection? {
        kept.values.first { $0.request.machine == machine && !$0.isOver }
    }
}

#endif

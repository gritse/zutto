//
//  WireError.swift
//  Hangar
//

/// What a peer of the session protocol sent that cannot be read. Each of them ends the
/// connection: after one, nothing that follows can be trusted to be where a frame
/// starts or to mean what it says.
nonisolated enum WireError: Error, Equatable {
    /// A frame announces a payload of this many bytes, more than a frame may carry.
    case frameTooLarge(Int)
}

//
//  WireError.swift
//  Hangar
//

/// What a peer of the session protocol sent that cannot be read. Each of them ends the
/// connection: after one, nothing that follows can be trusted to be where a frame
/// starts or to mean what it says.
public nonisolated enum WireError: Error, Equatable {
    /// A frame announces a payload of this many bytes, more than a frame may carry.
    case frameTooLarge(Int)

    /// A message is not JSON, or not a message. The text says what the reader of the
    /// JSON made of it.
    case malformedMessage(String)

    /// A message of a type that is known came without what that type carries.
    case missingBody(type: String)

    /// Something else came first where a `hello` has to.
    case helloExpected

    /// A `hello` came a second time.
    case helloRepeated

    /// A credit frame holds this many bytes, and not the four of its number.
    case malformedCredit(Int)

    /// A paint's steps say they take this many bytes, and another number arrived.
    case paintMismatch(announced: Int, arrived: Int)

    /// A paint's bytes were followed by something that is neither more of them nor
    /// the message that says how they divide.
    case paintInterrupted

    /// More bytes arrived for one paint than a paint may have, which is this many.
    case paintTooLarge(limit: Int)

    /// What went wrong, for the peer that sent it and for a log. Not for the person.
    public var message: String {
        switch self {
        case .frameTooLarge(let size):
            "a frame of \(size) bytes exceeds \(WireFrame.maxPayload)"

        case .malformedMessage(let detail):
            "a message could not be read: \(detail)"

        case .missingBody(let type):
            "a message of type \(type) came without its body"

        case .helloExpected:
            "the first frame was not a hello"

        case .helloRepeated:
            "a hello came a second time"

        case .malformedCredit(let size):
            "a credit of \(size) bytes is not a number of 4 bytes"

        case .paintMismatch(let announced, let arrived):
            "a paint's steps take \(announced) bytes, and \(arrived) arrived"

        case .paintInterrupted:
            "another frame came between a paint's bytes and its message"

        case .paintTooLarge(let limit):
            "a paint of more than \(limit) bytes"
        }
    }
}

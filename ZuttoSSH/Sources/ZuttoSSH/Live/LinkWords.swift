//
//  LinkWords.swift
//  Zutto
//

internal import Network
internal import NIOCore
internal import NIOSSH

/// What is said of an error, for whoever logs it: its kind, never what it carries. An
/// error of the SSH library describes itself with what was being sent or what the
/// machine said, a typed line, a host key, a text of the machine's choosing, and none
/// of that may leave here. So the library's errors and this package's own are named by
/// their kind alone, and any other error's own words are cut short and cleaned.
enum LinkWords {
    /// The most that is kept of words this package did not choose.
    static let longest = 200

    static func words(for error: any Error) -> String {
        switch error {
        case let error as NIOSSHError: "NIOSSHError.\(error.type)"
        case let trouble as SSHTrouble: "SSHTrouble.\(trouble.kind)"
        case let error as NWError: clean(error.debugDescription)
        case ChannelError.connectTimeout: "no answer in time"
        case ChannelError.ioOnClosedChannel, ChannelError.alreadyClosed, ChannelError.eof: "it is closed"
        default: clean(String(describing: error))
        }
    }

    /// Words of somebody else's choosing, as they may be kept: no more than `longest`
    /// characters, and none that controls a terminal, ends a line or is not shown.
    static func clean(_ words: String) -> String {
        var kept = String.UnicodeScalarView()

        for scalar in words.unicodeScalars where isKept(scalar) {
            kept.append(scalar)

            if kept.count == longest {
                break
            }
        }

        return String(kept)
    }

    private static func isKept(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned:
            false
        default:
            !scalar.properties.isDefaultIgnorableCodePoint
        }
    }
}

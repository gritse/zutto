//
//  StandardStreams.swift
//  Hangar
//

import Darwin

/// The two descriptors the session protocol travels over in a session process, taken
/// off its standard input and output.
///
/// The app starts the process with a pipe on each. The protocol cannot stay there:
/// SwiftTerm prints to standard output in places (`LocalProcess.swift` 339,
/// `Terminal.swift` 5506, 8118 and 8941 at `6d86d9f`), and a line of text between two
/// frames ends the connection. So the protocol moves to descriptors of its own,
/// standard output goes where standard error goes, and standard input reads nothing.
///
/// The new descriptors are closed when a program is started. That matters: SwiftTerm
/// starts the shell with `forkpty` and `execve` and closes nothing first (`Pty.swift`
/// 113–139 at `6d86d9f`), so without it the shell and every program in it would hold
/// the connection, and the app would not see its end when the session process dies.
nonisolated struct StandardStreams {
    /// What could not be done to the descriptors, each with the system's `errno`.
    enum Failure: Error, Equatable {
        /// A descriptor could not be duplicated.
        case duplicating(Int32)

        /// A standard descriptor could not be pointed elsewhere.
        case redirecting(Int32)

        /// `/dev/null` could not be opened.
        case openingNull(Int32)

        /// The failure in words, for a log.
        var message: String {
            switch self {
            case .duplicating(let code):
                "a standard descriptor could not be duplicated: \(String(cString: strerror(code)))"

            case .redirecting(let code):
                "a standard descriptor could not be pointed elsewhere: \(String(cString: strerror(code)))"

            case .openingNull(let code):
                "/dev/null could not be opened: \(String(cString: strerror(code)))"
            }
        }
    }

    /// Where the window's requests arrive.
    let input: Int32

    /// Where what the session tells the window goes.
    let output: Int32

    /// The lowest number a descriptor of the protocol gets: above the standard three,
    /// also when one of those is closed.
    private static let lowestDescriptor: Int32 = 3

    /// Takes the protocol off the standard descriptors. Call it once, before anything
    /// else runs in the process.
    ///
    /// - Parameters:
    ///   - input: The descriptor the requests arrive on. From here on it reads nothing.
    ///   - output: The descriptor the answers go out on. From here on, what is written
    ///     to it goes where `errors` goes.
    ///   - errors: Where what is printed is to go.
    ///
    ///   A test hands in pipes in place of the standard three.
    static func take(
        input: Int32 = STDIN_FILENO,
        output: Int32 = STDOUT_FILENO,
        errors: Int32 = STDERR_FILENO
    ) throws(Failure) -> StandardStreams {
        let requests = fcntl(input, F_DUPFD_CLOEXEC, lowestDescriptor)

        guard requests >= 0 else {
            throw .duplicating(errno)
        }

        let answers = fcntl(output, F_DUPFD_CLOEXEC, lowestDescriptor)

        guard answers >= 0 else {
            let code = errno

            close(requests)

            throw .duplicating(code)
        }

        do throws(Failure) {
            try redirect(output, to: errors)
            try pointAtNothing(input)
        } catch {
            close(requests)
            close(answers)

            throw error
        }

        return StandardStreams(input: requests, output: answers)
    }

    /// What is written to `descriptor` goes where `target` goes from here on.
    private static func redirect(_ descriptor: Int32, to target: Int32) throws(Failure) {
        guard dup2(target, descriptor) >= 0 else {
            throw .redirecting(errno)
        }
    }

    /// Reading `descriptor` finds nothing from here on.
    private static func pointAtNothing(_ descriptor: Int32) throws(Failure) {
        let null = open("/dev/null", O_RDONLY | O_CLOEXEC)

        guard null >= 0 else {
            throw .openingNull(errno)
        }

        defer {
            close(null)
        }

        try redirect(descriptor, to: null)
    }
}

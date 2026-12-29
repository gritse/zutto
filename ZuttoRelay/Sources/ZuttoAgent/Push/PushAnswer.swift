//
//  PushAnswer.swift
//  Zutto Agent
//

import Foundation

/// What came of one try to hand a message to the server.
nonisolated enum PushAnswer: Codable, Equatable, Sendable {
    /// The server handed it on.
    case taken

    /// The server knows no way to the phone just now.
    case unknownAddress

    /// The phone took this machine off.
    case removed

    /// The message is wrong in itself, which no other try mends. With the server's word.
    case refused(String)

    /// Not now: worth another try, after so many seconds when the server said how many.
    /// With why, for the log.
    case later(after: Int?, why: String)

    /// This machine has no certificates to know a server by.
    case noCertificates
}

nonisolated extension PushAnswer {
    /// What a response of the server says.
    ///
    /// Only an answer that is the server's own is acted on: a problem (`application/problem+json`)
    /// whose `code` is known and comes with the status it belongs to. What stands in front of
    /// the server has answers of its own, a 404 or a 403 among them, and a phone that is
    /// there would be forgotten for one: any other answer is worth another try.
    ///
    /// - Parameters:
    ///   - status: The HTTP status.
    ///   - contentType: The header `Content-Type`, if any.
    ///   - retryAfter: The header `Retry-After`, if any.
    ///   - body: What came with it, or its beginning.
    init(status: Int, contentType: String?, retryAfter: String?, body: Data) {
        guard status != 201 else {
            self = .taken

            return
        }

        let code = Self.code(contentType: contentType, body: body)

        switch (status, code) {
        case (404, "unknown_address"):
            self = .unknownAddress

        case (410, "removed"):
            self = .removed

        case (400, "invalid"), (405, "no_such_method"), (413, "too_large"), (415, "wrong_content_type"):
            self = .refused(code ?? "")

        case (429, "too_many"), (503, "unavailable"):
            self = .later(after: Self.seconds(retryAfter), why: "\(status) \(code ?? "")")

        default:
            self = .later(after: nil, why: code.map { "\(status) \($0)" } ?? "\(status), which is not the server's own answer")
        }
    }

    /// The word of a problem, when it is one and the word looks like one.
    private static func code(contentType: String?, body: Data) -> String? {
        struct Problem: Decodable {
            let code: String
        }

        let type = contentType?.split(separator: ";").first?.trimmingCharacters(in: .whitespaces).lowercased()

        guard type == "application/problem+json", let code = try? JSONDecoder().decode(Problem.self, from: body).code else {
            return nil
        }

        let isAWord = (1...40).contains(code.utf8.count) && code.utf8.allSatisfy { UInt8(ascii: "a")...UInt8(ascii: "z") ~= $0 || $0 == UInt8(ascii: "_") }

        return isAWord ? code : nil
    }

    /// The seconds in a `Retry-After`. The header can also say a date, which the server never
    /// does: that is none.
    private static func seconds(_ header: String?) -> Int? {
        header.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 >= 0 ? $0 : nil }
    }
}

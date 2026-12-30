//
//  PushServerAnswer.swift
//  ZuttoEngine
//

internal import Foundation

/// What the server that passes messages on answered this phone.
nonisolated enum PushServerAnswer: Equatable, Sendable {
    /// It knows the phone as it was told, and wants to be told again after so many seconds.
    case stored(refreshAfter: Int)

    /// It knows the phone no more.
    case ended

    /// There is a registration of that name with another secret.
    case wrongSecret

    /// One of the addresses is somebody's already. It does not say which.
    case addressTaken

    /// The request is wrong in itself, which only another app mends. With the server's word.
    case mistake(String)

    /// It was asked too often, and wants to be left alone for so many seconds.
    case tooMany(after: Int)

    /// It cannot now, and says itself so, perhaps with the seconds until it may.
    case unavailable(after: Int?)

    /// No answer, or none of the server's own: whether the request arrived is not known.
    case noAnswer
}

nonisolated extension PushServerAnswer {
    /// How long the server is left alone when it does not say.
    static let usualPause = 60

    /// How often the server may want to be told anew, in seconds: from an hour to 30 days.
    static let refreshes = 3_600...2_592_000

    /// The longest a server is left alone on its word, in seconds.
    static let longestPause = 86_400

    /// What a response says.
    ///
    /// Only an answer that is the server's own is acted on: what it stored, or a problem
    /// (`application/problem+json`) whose `code` is known and comes with the status it
    /// belongs to. What stands in front of the server has answers of its own, a 404 or a
    /// 403 among them, and so has a network that wants a login first.
    init(status: Int, contentType: String?, retryAfter: String?, body: Data) {
        struct Stored: Decodable {
            let refreshAfter: Int

            enum CodingKeys: String, CodingKey {
                case refreshAfter = "refresh_after"
            }
        }

        let code = Self.code(contentType: contentType, body: body)
        let seconds = Self.seconds(retryAfter).map { min($0, Self.longestPause) }

        switch (status, code) {
        case (200, _):
            guard let stored = try? JSONDecoder().decode(Stored.self, from: body) else {
                self = .noAnswer

                return
            }

            self = .stored(refreshAfter: min(max(stored.refreshAfter, Self.refreshes.lowerBound), Self.refreshes.upperBound))

        case (204, _):
            self = .ended

        case (401, "wrong_secret"):
            self = .wrongSecret

        case (409, "address_taken"):
            self = .addressTaken

        case (400, "invalid"), (400, "unknown_app"), (405, "no_such_method"), (413, "too_large"), (415, "wrong_content_type"):
            self = .mistake(code ?? "")

        case (429, "too_many"):
            self = .tooMany(after: max(seconds ?? Self.usualPause, 1))

        // A path the server does not have is one it does not have yet, or no more.
        case (500, "internal"), (503, "unavailable"), (404, "no_such_path"):
            self = .unavailable(after: seconds)

        default:
            self = .noAnswer
        }
    }

    /// The word of a problem, when it is one.
    private static func code(contentType: String?, body: Data) -> String? {
        struct Problem: Decodable {
            let code: String
        }

        let type = contentType?.split(separator: ";").first?.trimmingCharacters(in: .whitespaces).lowercased()

        guard type == "application/problem+json" else {
            return nil
        }

        return try? JSONDecoder().decode(Problem.self, from: body).code
    }

    /// The seconds in a `Retry-After`. The header can also say a date, which the server
    /// never does: that is none.
    private static func seconds(_ header: String?) -> Int? {
        header.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 >= 0 ? $0 : nil }
    }
}

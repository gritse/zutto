//
//  FakeCloseQuestions.swift
//  Hangar
//

/// Stands in for the alert in previews and tests: it records what it was asked to show
/// and puts nothing on screen. A test answers in the person's place.
final class FakeCloseQuestions: CloseQuestionAsking {
    /// One thing the fake was asked to do.
    enum Call: Equatable {
        case ask(CloseConfirmation)
        case withdraw
    }

    var onAnswer: (CloseAnswer) -> Void = { _ in }

    /// Everything the fake was asked to do, in order.
    private(set) var calls: [Call] = []

    func ask(_ confirmation: CloseConfirmation) {
        calls.append(.ask(confirmation))
    }

    func withdraw() {
        calls.append(.withdraw)
    }

    /// Answers the open question as the person would: `true` to close, `false` to keep.
    func answer(_ shouldClose: Bool) {
        onAnswer(shouldClose ? .close : .keep)
    }

    /// Answers the open question as the person would, with the box ticked or not.
    func answer(_ answer: CloseAnswer) {
        onAnswer(answer)
    }
}

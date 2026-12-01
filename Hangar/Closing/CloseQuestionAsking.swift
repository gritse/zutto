//
//  CloseQuestionAsking.swift
//  Hangar
//

/// Puts the question "close this although something is still running?" in front of the
/// person, one question at a time, and reports the answer.
protocol CloseQuestionAsking: AnyObject {
    /// Receives the person's answer: `true` to close, `false` to keep.
    var onAnswer: (Bool) -> Void { get set }

    /// Shows the question. It stays until the person answers it or it is withdrawn.
    func ask(_ confirmation: CloseConfirmation)

    /// Takes the open question away without an answer, because what it was about is gone.
    func withdraw()
}

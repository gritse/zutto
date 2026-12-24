//
//  PromptSignal.swift
//  Zutto
//

/// What a shell that Zutto started with its script says at each prompt, and nothing
/// else says: an escape sequence of Zutto's own, OSC 98886, with no value. It says
/// that the shell is at a prompt, where it may be in another folder than before, and
/// never which folder: where a shell is, is asked of the system alone.
///
/// The session's headless terminal hears it (`RelayOutput.directoryReported`). Every
/// other terminal, a window's own among them, passes over it as over any sequence it
/// does not know: it shows nothing, keeps nothing and answers nothing.
///
/// The number is one no terminal or tool is known to use: it spells ZUTTO on a
/// telephone's keys, and is far from the numbers others took (7, 133, 633, 777, 1337,
/// 3008, 5522, 7501 and their neighbours). OSC 7 is left to the person's own setup,
/// whose value a terminal keeps for links, and OSC 133 to programs that mark their
/// prompts, by which a terminal changes what a click does.
public nonisolated enum PromptSignal {
    /// The number of the sequence.
    public static let code = 98886

    /// The sequence, as a shell's script writes it.
    public static let bytes = Array("\u{1B}]\(code)\u{07}".utf8)
}

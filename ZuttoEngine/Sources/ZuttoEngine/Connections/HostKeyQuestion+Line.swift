//
//  HostKeyQuestion+Line.swift
//  ZuttoEngine
//

nonisolated extension HostKeyQuestion {
    /// The question about a key a machine showed, from the key's line.
    init(machine: Machine.ID, showing line: String) {
        let shown = HostKey(line: line)

        self.init(machine: machine, shown: shown, command: "ssh-keygen -lf \(shown.file)")
    }
}

//
//  HostKey+Line.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension HostKey {
    /// A host key as a person compares it, from its line as it is kept.
    init(line: String) {
        let key = SSHHostKey(line: line)

        self.init(kind: Self.kind(named: key?.kind ?? ""), fingerprint: key?.fingerprint ?? "")
    }

    /// The file of this kind of key on a machine, as OpenSSH names it.
    var file: String {
        "/etc/ssh/ssh_host_\(kind.lowercased())_key.pub"
    }

    /// A kind of key as `ssh-keygen -l` prints it, from SSH's name for it.
    private static func kind(named name: String) -> String {
        switch name {
        case "ssh-ed25519": "ED25519"
        case _ where name.hasPrefix("ecdsa-sha2-"): "ECDSA"
        default: name.uppercased()
        }
    }
}

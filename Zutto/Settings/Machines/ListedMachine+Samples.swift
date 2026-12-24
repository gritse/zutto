//
//  ListedMachine+Samples.swift
//  Zutto
//

import ZuttoClient

nonisolated extension ListedMachine {
    /// A machine of the list in each state its row can show, for previews.
    static let samples = [
        sample(.sampleMac(name: "Studio Mac", destination: "studio"), .ready),
        sample(.sample(name: "build-server", destination: "me@build.example.com"), .connecting),
        sample(.sample(), .reconnecting(.noReply)),
        sample(.sampleMac(name: "Old Mac", destination: "old-mac"), .agentUnreachable(.olderVersion)),
        sample(.sample(name: "Lab", destination: "lab"), .ready, endsAtLogout: true),
        sample(.sample(name: "Attic", destination: "attic", isEnabled: false), .connecting),
        sample(
            .sample(
                name: "The machine in the far corner of the second floor that nobody has restarted since it was carried there in the spring",
                destination: "somebody-with-a-long-name@a-machine-with-a-long-name.in-a-department.of-an-organisation.example.com"
            ),
            .agentUnreachable(.programNotFound)
        ),
        sample(
            .sample(
                name: "Far away",
                destination: "somebody-with-a-long-name@a-machine-with-a-long-name.in-a-department.of-an-organisation.with-a-long-name.example.com"
            ),
            .ready
        ),
    ]

    private static func sample(_ machine: RemoteMachine, _ status: MachineStatus, endsAtLogout: Bool? = nil) -> ListedMachine {
        ListedMachine(
            machine: machine,
            header: SidebarSection(id: .machine(machine.id), status: status, endsAtLogout: endsAtLogout),
            version: status == .ready ? "0.1.8 (12)" : nil,
            canMoveUp: true,
            canMoveDown: true
        )
    }
}

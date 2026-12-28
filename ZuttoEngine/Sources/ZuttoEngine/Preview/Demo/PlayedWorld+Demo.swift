//
//  PlayedWorld+Demo.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol

// The machines of the app's demo, and what runs in their tabs. Both are connected: a machine that is
// not would be taken for a fault of the app's. Every name in them is made up.

extension PlayedWorld {
    /// Whether the demo's assistant is what runs in a tab.
    func isAssistant(in tab: WorkspaceTab.ID) -> Bool {
        tabs.programs[tab] is DemoAssistant
    }

    /// What runs in a tab that was opened in the demo, or on a machine that was added there.
    func demoProgram(in tab: WorkspaceTab.ID) -> (any PlayedProgram)? {
        machine(tab.machine).map { demoProgram(.shell(), in: tab.session, of: $0) }
    }

    func demoProgram(_ tab: DemoTab, in session: String, of machine: PlayedMachine) -> any PlayedProgram {
        let agent = machine.agent

        /// What the program tells its terminal of itself; `nil`: it is gone.
        func report(_ signal: TabSignal?) {
            let record = signal.flatMap { PlayedCatalog.record(of: $0, since: .zero, isClaudeCode: false, now: Date()) }

            agent.happen(.status([session: record.map { [$0] } ?? []]))
        }

        switch tab {
        case .shell(let rows):
            return DemoShell(at: place(of: session, on: machine), rows: rows)

        case .running(let rows):
            return DemoShell(at: place(of: session, on: machine), rows: rows, isRunning: true, onInterrupt: {
                let directory = agent.facts[session]?.directory

                report(nil)
                agent.happen(.status([:], titles: [session: "zsh"]))
                agent.happen(.facts([session: CatalogFacts(directory: directory, executable: "/bin/zsh", pid: 1, atPrompt: true)]))
            })

        case .assistant(let said):
            return DemoAssistant(said: said, timing: timing) { report($0) }
        }
    }

    private func place(of session: String, on machine: PlayedMachine) -> DemoShell.Place {
        let user = store?.state.machines.record(machine.id)?.user ?? "kim"
        let home = (machine.system == .mac ? "/Users/" : "/home/") + user
        let listed = machine.agent.catalog.sessions.first { $0.id == session }

        return DemoShell.Place(
            machine: machine.host.split(separator: ".").first.map(String.init) ?? machine.host,
            user: user,
            home: home,
            directory: machine.agent.facts[session]?.directory ?? listed?.directory ?? home
        )
    }
}

nonisolated extension PreviewTab {
    /// A tab of the demo.
    fileprivate static func demo(
        _ label: String,
        _ demo: DemoTab,
        signal: TabSignal? = nil,
        minutes: Int64? = nil,
        running: WorkspaceTab.Running = .prompt,
        in directory: String
    ) -> PreviewTab {
        var tab = PreviewTab(label, signal: signal, since: minutes.map { .seconds($0 * 60) }, running: running, directory: directory)

        tab.demo = demo

        return tab
    }
}

nonisolated extension PreviewMachine {
    static let demo = [
        PreviewMachine("Studio Mac", system: .mac, items: [
            .workspace("Weather App", icon: "cloud", color: .blue, tabs: [
                .demo("assistant", .assistant(asked), signal: .needsYou, minutes: 4, running: .program("assistant"), in: "/Users/kim/weather"),
                .demo("run tests", .running(testing), signal: .working, minutes: 2, running: .program("tests"), in: "/Users/kim/weather"),
                .demo("zsh", .shell(), in: "/Users/kim/weather"),
            ]),
            .workspace("Notes", icon: "book", tabs: [
                .demo("zsh", .shell(), in: "/Users/kim/notes"),
            ]),
        ]),
        PreviewMachine("Linux Server", items: [
            .workspace("Storefront", icon: "cart", color: .green, tabs: [
                .demo("npm run dev", .running(serving), signal: .working, minutes: 42, running: .program("node"), in: "/home/kim/storefront"),
                .demo("assistant", .assistant(answered), signal: .finished, minutes: 12, running: .program("assistant"), in: "/home/kim/storefront"),
            ]),
            .folder("Clients", [
                .workspace("Payments", icon: "shippingbox", color: .orange, tabs: [
                    .demo("pytest", .shell(failed), signal: .failed, minutes: 3, in: "/home/kim/payments"),
                ]),
                .workspace("Infra", icon: "server.rack", tabs: [
                    .demo("assistant", .assistant([]), signal: .idle, minutes: 180, running: .program("assistant"), in: "/home/kim/infra"),
                ]),
            ]),
        ]),
    ]

    private static let asked: [DemoAssistant.Said] = [
        .you("The forecast shows yesterday's date after midnight. Can you fix it?"),
        .assistant("The date is read once, when the app starts. I can read it again each time the forecast is shown, and add a test for midnight. Shall I?"),
    ]

    private static let answered: [DemoAssistant.Said] = [
        .you("Why is a coupon applied twice?"),
        .assistant("It is taken off when it is entered, and once more when the order is placed. I took the second one out, and the 42 tests pass."),
    ]

    private static let testing: [DemoRow] = [
        DemoRow("$ ", "2") + "run tests",
        "",
        DemoRow("passed", "32") + "  the forecast of today is shown first",
        DemoRow("passed", "32") + "  a place without a forecast says so",
        DemoRow("passed", "32") + "  wind is shown in the unit of the region",
        "",
        "Running 3 more tests.",
    ]

    private static let serving: [DemoRow] = [
        DemoRow("$ ", "2") + "npm run dev",
        "",
        "storefront is served at http://localhost:3000",
        "",
        DemoRow("200", "32") + "  GET /",
        DemoRow("200", "32") + "  GET /cart",
        DemoRow("404", "31") + "  GET /favicon.ico",
        "",
        "Waiting for changes.",
    ]

    private static let failed: [DemoRow] = [
        DemoRow("$ ", "2") + "pytest",
        "",
        DemoRow("tests/test_payments.py", "") + DemoRow("  18 passed", "32"),
        DemoRow("tests/test_refunds.py", "") + DemoRow("   1 failed, 6 passed", "31"),
        "",
        DemoRow("test_refund_of_a_part: expected 12.50, got 12.05", "31"),
        "",
    ]
}

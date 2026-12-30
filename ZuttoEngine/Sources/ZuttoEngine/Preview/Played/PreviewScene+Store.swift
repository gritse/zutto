//
//  PreviewScene+Store.swift
//  ZuttoEngine
//

#if DEBUG

internal import ZuttoClient
internal import ZuttoProtocol

// The scenes' machines. Every name of a person, a host, a folder and a project in
// them is made up.

extension PreviewScene {
    /// A made-up store that shows the scene.
    func store() -> ZuttoStore {
        switch self {
        case .everyday:
            return .preview(Self.everydayMachines)

        case .firstLaunch:
            return .preview([])

        case .connecting:
            return .preview([PreviewMachine("Workshop", standing: .connecting(.reaching), items: nil)])

        case .hostKeyUnknown:
            return .preview([PreviewMachine("Workshop", standing: .troubled(Trouble(.hostKeyUnknown)), items: nil)])

        case .hostKeyChanged:
            return .preview([PreviewMachine("Workshop", standing: .troubled(Trouble(.hostKeyChanged)), items: nil)])

        case .loginRefused:
            return .preview([PreviewMachine("Workshop", standing: .troubled(Trouble(.loginRefused)), items: nil)])

        case .notReached:
            return .preview([PreviewMachine("Workshop", standing: .troubled(Trouble(.noAnswer)), items: Self.workshop)])

        case .olderZutto:
            return .preview([PreviewMachine("Workshop", standing: .troubled(Trouble(.agentTooOld)), items: nil)])

        case .troubles:
            return .preview(Self.troubledMachines)

        case .crowded:
            return .preview(Self.crowdedMachines)

        case .longNames:
            return .preview(Self.longNamedMachines)

        case .needsYou:
            return .preview(Self.machinesThatNeedThePerson)

        case .failedChange:
            return Self.storeWithFailedChanges()

        case .refusing:
            let store = ZuttoStore.preview(Self.everydayMachines)

            store.played?.refusesEverything = "the catalog cannot be written"

            return store

        case .unreadableList:
            return .preview(Self.everydayMachines, storage: .unreadable(isFromANewerApp: false))

        case .notSaved:
            return .preview(Self.everydayMachines, storage: .notSaved)

        case .keyUnusable:
            return .preview([PreviewMachine("Workshop", items: nil)], hasUsableKey: false)

        case .quiet:
            return .preview([
                PreviewMachine("Workshop", items: [
                    .workspace("Storefront", icon: "cart", color: .blue, tabs: [
                        PreviewTab("zsh", directory: "/home/kim/work/storefront"),
                        PreviewTab("vim src/cart/checkout.ts", running: .program("vim"), directory: "/home/kim/work/storefront"),
                    ]),
                    .workspace("Notes", icon: "book", tabs: [PreviewTab("zsh", directory: "/home/kim/notes")]),
                ]),
            ])

        case .noWorkspaces:
            return .preview([PreviewMachine("Workshop")])

        case .notifications:
            return .preview(Self.machinesThatTell)

        case .notificationsDenied:
            let store = ZuttoStore.preview(Self.machinesThatTell)

            store.played?.notifications.allowed = .denied

            return store

        case .notificationTapped:
            let store = ZuttoStore.preview([Self.machinesThatTell[0], Self.machinesThatTell[2]])

            store.turnNotifications(on: true)

            if let tab = store.tabsWithNews.first {
                store.director?.tapNotification(about: tab.id)
            }

            return store

        case .messageInEndedTab:
            let store = ZuttoStore.preview(Self.everydayMachines)

            if let tab = store.machines[0].workspaces?.first(where: { $0.name == "Old site" })?.tabs.first {
                store.messages.write("run the tests", with: [], in: tab.id)
            }

            return store
        }
    }

    // MARK: An ordinary day

    private static let storefront = "/home/kim/work/storefront"

    /// The list of the machine most scenes have: folders in folders, an icon and a
    /// colour, a workspace nobody named, and every signal a tab can show.
    static let workshop: [PreviewItem] = [
        .workspace("Storefront", icon: "cart", color: .blue, tabs: [
            PreviewTab("claude", signal: .needsYou, since: .seconds(4 * 60), runsClaudeCode: true, running: .program("claude"), directory: storefront),
            PreviewTab("npm run dev", signal: .working, since: .seconds(42 * 60), running: .program("node"), directory: storefront),
            PreviewTab("zsh", directory: storefront),
        ]),
        .folder("Clients", [
            .workspace("Payments API", icon: "shippingbox", color: .green, tabs: [
                PreviewTab("claude", signal: .finished, since: .seconds(12 * 60), runsClaudeCode: true, running: .program("claude"), directory: "/home/kim/clients/payments"),
                PreviewTab("pytest", signal: .failed, since: .seconds(3 * 60), directory: "/home/kim/clients/payments"),
            ]),
            .folder("Archive", [
                .workspace("Old site", tabs: [
                    PreviewTab("zsh", ended: .lost, directory: "/home/kim/clients/old-site"),
                ]),
            ]),
        ]),
        .workspace("Infra", icon: "server.rack", color: .orange, tabs: [
            PreviewTab("claude", signal: .idle, since: .seconds(3 * 3600), runsClaudeCode: true, running: .program("claude"), directory: "/home/kim/infra"),
            PreviewTab("htop", running: .program("htop"), directory: "/home/kim"),
        ]),
        .workspace("", tabs: [
            PreviewTab("vim notes.md", running: .program("vim"), directory: "/home/kim/notes"),
        ]),
    ]

    static let everydayMachines: [PreviewMachine] = [
        PreviewMachine("Workshop", items: workshop),
        PreviewMachine("Mac Studio", system: .mac, standing: .connecting(.reaching), items: nil),
        PreviewMachine("Old Laptop", standing: .troubled(Trouble(.noAnswer)), endsAtLogout: true, items: [
            .workspace("Notes", icon: "book", tabs: [
                PreviewTab("vim journal.md", running: .program("vim"), directory: "/home/kim/notes"),
                PreviewTab("zsh", directory: "/home/kim"),
            ]),
        ]),
    ]

    // MARK: Troubles

    /// One machine for each kind of trouble, called after it, one that ends its sessions at
    /// logout, and one whose Zutto hands over. Only a Mac says that its agent does not run.
    private static let troubledMachines: [PreviewMachine] = Trouble.Kind.allCases.map { kind in
        PreviewMachine(kind.rawValue, system: kind == .agentNotRunning ? .mac : .linux, standing: .troubled(Trouble(kind)), items: nil)
    } + [
        PreviewMachine("endsAtLogout", endsAtLogout: true, items: [
            .workspace("Notes", icon: "book", tabs: [PreviewTab("zsh", directory: "/home/kim/notes")]),
        ]),
        PreviewMachine("updating", standing: .updating, items: [
            .workspace("Storefront", icon: "cart", tabs: [PreviewTab("zsh", directory: storefront)]),
        ]),
    ]

    // MARK: Many, and long

    private static let signals: [TabSignal?] = [nil, .idle, .working, nil, .finished, .needsYou, nil, .failed, .working, .idle]

    private static let crowdedMachines: [PreviewMachine] = (1...10).map { machine in
        PreviewMachine("Build \(machine)", system: machine % 4 == 0 ? .mac : .linux, items: (1...5).map { workspace in
            .workspace("Project \(machine).\(workspace)", tabs: (1...6).map { tab in
                let signal = signals[(machine * 7 + workspace * 3 + tab) % signals.count]

                return PreviewTab(
                    tab == 1 ? "claude" : "task \(tab)",
                    signal: signal,
                    since: signal == nil ? nil : .seconds(Int64(60 * (machine + workspace * tab))),
                    runsClaudeCode: tab == 1,
                    directory: "/home/kim/build/\(machine)/\(workspace)"
                )
            })
        })
    }

    private static let longNamedMachines: [PreviewMachine] = [
        PreviewMachine("The workstation under the desk in the back office that nobody dares to switch off", items: [
            .workspace("A workspace whose name was typed by somebody who had a great deal to say about what happens in it", icon: "brain", color: .purple, tabs: [
                PreviewTab("claude --resume the-very-long-conversation-about-the-migration-of-the-billing-tables", signal: .needsYou, since: .seconds(90), runsClaudeCode: true),
                PreviewTab("/home/kim/work/a/path/that/goes/on/and/on/through/many/folders/until/it/ends/here", named: true),
                PreviewTab("x"),
            ]),
            .folder("🚀 Launch day 🎉 with a folder name that is long too, as folders have names of any length", [
                .workspace("🧪 Tests ✅❌", icon: "testtube.2", color: .pink, tabs: [
                    PreviewTab("👩‍💻 pairing 👨‍👩‍👧‍👦", signal: .working, since: .seconds(600)),
                    PreviewTab("🔥", signal: .failed, since: .seconds(30)),
                ]),
            ]),
            .workspace("مشروع المتجر الإلكتروني", icon: "cart", color: .green, tabs: [
                PreviewTab("اختبار الدفع", named: true, signal: .finished, since: .seconds(300)),
                PreviewTab("خادم التطوير 3000", signal: .working, since: .seconds(1200)),
            ]),
            .workspace("פרויקט החנות", icon: "globe", color: .yellow, tabs: [
                PreviewTab("בדיקות תשלום", named: true, signal: .needsYou, since: .seconds(45)),
                PreviewTab("שרת פיתוח mixed with English and 123", signal: .idle, since: .seconds(7200)),
            ]),
            .workspace("Zażółć gęślą jaźń", tabs: [
                PreviewTab("żółw.txt — łąka", named: true),
            ]),
        ]),
        PreviewMachine("מחשב נייד", system: .mac, standing: .troubled(Trouble(.noAnswer)), items: nil),
        PreviewMachine("خادم", standing: .connecting(.reaching), items: nil),
    ]

    private static let machinesThatNeedThePerson: [PreviewMachine] = [
        PreviewMachine("Workshop", items: [
            .workspace("Storefront", icon: "cart", color: .blue, tabs: [
                PreviewTab("claude", signal: .needsYou, since: .seconds(40), runsClaudeCode: true, directory: storefront),
                PreviewTab("claude", signal: .needsYou, since: .seconds(26 * 60), runsClaudeCode: true, directory: storefront + "/admin"),
                PreviewTab("npm run dev", signal: .working, since: .seconds(3600), running: .program("node"), directory: storefront),
            ]),
            .workspace("Payments API", icon: "shippingbox", color: .green, tabs: [
                PreviewTab("claude", signal: .finished, since: .seconds(8 * 60), runsClaudeCode: true, directory: "/home/kim/clients/payments"),
                PreviewTab("pytest", signal: .failed, since: .seconds(2 * 60), directory: "/home/kim/clients/payments"),
                PreviewTab("claude", signal: .working, since: .seconds(5 * 60), runsClaudeCode: true, directory: "/home/kim/clients/payments"),
            ]),
        ]),
        PreviewMachine("Mac Studio", system: .mac, items: [
            .workspace("Zutto", icon: "swift", color: .orange, tabs: [
                PreviewTab("claude", signal: .needsYou, since: .seconds(3 * 3600), runsClaudeCode: true, directory: "/Users/kim/work/zutto"),
                PreviewTab("xcodebuild test", signal: .finished, since: .seconds(90), directory: "/Users/kim/work/zutto"),
                PreviewTab("zsh", directory: "/Users/kim"),
            ]),
        ]),
    ]

    // MARK: Telling this phone

    private static let machinesThatTell: [PreviewMachine] = [
        PreviewMachine("Studio", system: .mac, items: workshop),
        PreviewMachine("Laptop", standing: .troubled(Trouble(.noAnswer)), items: [
            .workspace("Notes", icon: "book", tabs: [PreviewTab("zsh", directory: "/home/kim/notes")]),
        ]),
        PreviewMachine("Workshop", items: [
            .workspace("Infra", icon: "server.rack", color: .orange, tabs: [PreviewTab("htop", running: .program("htop"), directory: "/home/kim")]),
        ]).telling(.isTooOld),
        PreviewMachine("Attic", items: [
            .workspace("Backups", icon: "archivebox", tabs: [PreviewTab("zsh", directory: "/home/kim")]),
        ]).telling(.fails(MobileState.unreachable)),
    ]

    // MARK: A change that failed

    /// The everyday list with two changes that failed: a new tab the machine
    /// refused, in the words a machine refuses its 257th tab with, which is the
    /// notice that is up, and behind it a name asked of a machine that is not
    /// connected.
    private static func storeWithFailedChanges() -> ZuttoStore {
        let store = ZuttoStore.preview(everydayMachines)

        guard let workshop = store.machines.first, let workspace = workshop.workspaces?.first, let laptop = store.machines.last else {
            return store
        }

        let catalog = workshop.id.catalog
        let asked = store.state.catalog?.machines[catalog]?.asked ?? 0

        store.newTab(in: workspace.id)

        // The machine's answer, which its played agent would give a moment later.
        if let request = store.state.catalog?.machines[catalog]?.pending.keys.first(where: { $0 > asked }) {
            store.send(.catalog(.replied(catalog, .refused(id: request, "a catalog has at most 256 sessions"))))
        }

        if let tab = laptop.workspaces?.first?.tabs.first {
            store.rename(tab.id, to: "journal")
        }

        return store
    }
}

#endif

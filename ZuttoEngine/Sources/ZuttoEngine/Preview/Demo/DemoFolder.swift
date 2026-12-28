//
//  DemoFolder.swift
//  ZuttoEngine
//

/// What the demo's shell says of a folder, by its name. Every one of them is made up.
nonisolated struct DemoFolder {
    private let folders: [String]
    private let files: [String]

    /// The files that were changed, or `nil` where there is no repository.
    private let changed: [String]?

    init(_ path: String) {
        switch path.split(separator: "/").last {
        case "storefront":
            folders = ["docs", "src"]
            files = ["README.md", "package.json"]
            changed = ["src/cart/checkout.ts", "src/cart/totals.test.ts"]

        case "payments":
            folders = ["payments", "tests"]
            files = ["README.md", "pyproject.toml"]
            changed = ["tests/test_refunds.py"]

        case "infra":
            folders = ["hosts", "roles"]
            files = ["README.md", "site.yml"]
            changed = []

        case "weather":
            folders = ["Weather", "WeatherTests"]
            files = ["README.md"]
            changed = ["Weather/ForecastView.swift"]

        case "notes":
            folders = []
            files = ["ideas.md", "journal.md"]
            changed = nil

        default:
            folders = ["notes", "work"]
            files = []
            changed = nil
        }
    }

    var listing: DemoRow {
        let names = folders.map { DemoRow($0, "1;34") } + files.map { DemoRow($0) }

        return names.dropFirst().reduce(names.first ?? "") { $0 + "  " + $1 }
    }

    var status: [DemoRow] {
        guard let changed else {
            return ["fatal: not a git repository (or any of the parent directories): .git"]
        }

        guard !changed.isEmpty else {
            return ["On branch main", "nothing to commit, working tree clean"]
        }

        return ["On branch main", "Changes not staged for commit:"]
            + changed.map { DemoRow("        modified:   " + $0, "31") }
            + ["", "no changes added to commit"]
    }
}

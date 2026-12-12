//
//  ToolFolder.swift
//  Zutto
//

/// The folder of the link to `zutto`, the app's command-line tool
/// (`Application Support/Zutto/bin`), as a shell on this Mac is told it: named by
/// `ZUTTO_BIN_DIR`, which outlives an rc file that sets `PATH` anew, and put last on
/// `PATH`, so that `zutto` is found and nothing of the person's is shadowed. A shell on
/// another machine is told nothing: the config there is that machine's.
public nonisolated enum ToolFolder {
    /// The variable that names the folder.
    public static let variable = "ZUTTO_BIN_DIR"

    /// The tool's name in the folder.
    public static let toolName = "zutto"

    /// The search path a shell gets when the environment has none, as `/usr/bin/login`
    /// gives one.
    static let fallbackPath = "/usr/bin:/bin:/usr/sbin:/sbin"

    /// Names the folder in the variables and puts it last on `PATH`, once.
    public static func add(_ folder: String, to variables: inout [String: String]) {
        variables[variable] = folder

        let path = variables["PATH", default: ""].isEmpty ? fallbackPath : variables["PATH", default: ""]

        guard !path.split(separator: ":").contains(Substring(folder)) else {
            variables["PATH"] = path

            return
        }

        variables["PATH"] = path + ":" + folder
    }
}

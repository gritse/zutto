//
//  HangarMain.swift
//  Hangar
//

import SwiftUI

/// Where Hangar's program starts: as the app, or as something that runs without a
/// window (`ProgramMode`).
///
/// This is decided before anything of the app exists. A session must never become an
/// application to the system: one that did would be taken for the running Hangar, and
/// opening Hangar would then fail (`docs/server-research.md`, section 12.10). So
/// `HangarApp.main()`, which makes the application object, is called for the app
/// alone.
///
/// It is not `async`: the app's own loop has to be the one the main thread runs, and
/// a main function that waits would run it inside a job of the main queue, in which
/// nothing else that belongs to the main actor could run again.
///
/// The program itself is a stub that only calls this (`HangarProgram/main.swift`):
/// its UUID is the same in every build, and the code's is not.
public enum HangarMain {
    public static func main() {
        guard let mode = ProgramMode(arguments: CommandLine.arguments) else {
            HangarApp.main()

            return
        }

        BackgroundProgram.run(mode)
    }
}

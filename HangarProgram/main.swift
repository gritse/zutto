//
//  main.swift
//  Hangar
//

// Hangar's program, `Contents/MacOS/Hangar`: it only hands over to the framework, where
// all of Hangar's code is (`HangarMain`).
//
// macOS grants the local network by the Mach-O UUID of an app's program, which is one
// for every build of a bundle identifier (`Scripts/pin-program-uuid.py`). The system
// keeps the format strings of a log line by the UUID of the image that holds them, and
// of a debugger and a crash report the symbols too: so this file holds no code that
// logs or fails, and the framework has a UUID of its own in every build
// (`docs/server-research.md`, section 12.10).

import HangarKit

HangarMain.main()

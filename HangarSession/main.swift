//
//  main.swift
//  hangar-session
//

import Darwin
import Foundation

// `hangar-session` holds the shell of one tab on the relay, in a process of its own
// inside Hangar.app. So far it only says how it is to be started.

FileHandle.standardError.write(Data("usage: hangar-session stdio\n".utf8))

exit(EX_USAGE)

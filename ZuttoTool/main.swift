//
//  main.swift
//  zutto
//

import Foundation

// `zutto`, the command-line tool inside Zutto.app (`Contents/Helpers/zutto`), reached
// through the link `Application Support/Zutto/bin/zutto`. What it does is in the app's
// `Tool/`, compiled into it too, where the tests reach it.

let context = ToolContext.live(executable: Bundle.main.executablePath, environment: ProcessInfo.processInfo.environment)
let answer = ZuttoTool.answer(to: Array(CommandLine.arguments.dropFirst()), in: context)

answer.write()
exit(answer.status)

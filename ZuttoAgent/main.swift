//
//  main.swift
//  Zutto Agent
//

// Zutto Agent's program: the daemon that starts the sessions of Zutto's tabs on this
// Mac, and the program of each of those sessions (`ProgramMode`). It runs without a
// window, and no application object is ever made. What it does is the package's
// library `ZuttoAgent`.

import ZuttoAgent

BackgroundProgram.run(arguments: CommandLine.arguments)

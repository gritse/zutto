//
//  main.swift
//  Hangar Agent
//

// Hangar Agent's program: the daemon that starts the sessions of Hangar's tabs on this
// Mac, and the program of each of those sessions (`ProgramMode`). It runs without a
// window, and no application object is ever made.

BackgroundProgram.run(ProgramMode(arguments: CommandLine.arguments))

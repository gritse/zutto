//
//  PhoneKey+State.swift
//  ZuttoEngine
//

nonisolated extension PhoneKey {
    init(_ state: PhoneKeyState) {
        switch state {
        case .awaited, .making: self = .making
        case .ready(let line): self = .ready(line: line)
        case .unusable: self = .unusable
        }
    }
}

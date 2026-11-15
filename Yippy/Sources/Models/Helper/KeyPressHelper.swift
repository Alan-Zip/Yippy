//
//  KeyPressHelper.swift
//  Yippy
//
//  Created by Matthew Davidson on 30/9/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Foundation
import CoreGraphics

class KeyPressHelper {

    func events(keyCode: CGKeyCode, flags: CGEventFlags) -> [CGEvent] {
        // Keep this synthetic chord's state separate from the user's keyboard.
        guard let source = CGEventSource(stateID: .privateState) else { return [] }
        let modifiers: [(CGKeyCode, CGEventFlags)] = [
            (59, .maskControl), (58, .maskAlternate),
            (56, .maskShift), (55, .maskCommand)
        ].filter { flags.contains($0.1) }
        var events: [CGEvent] = []
        var activeFlags: CGEventFlags = []
        func append(_ code: CGKeyCode, down: Bool, modifier: Bool = false) -> Bool {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return false }
            if modifier { event.type = .flagsChanged }
            event.flags = activeFlags
            events.append(event)
            return true
        }
        for (code, flag) in modifiers {
            activeFlags.formUnion(flag)
            guard append(code, down: true, modifier: true) else { return [] }
        }
        activeFlags = flags
        guard append(keyCode, down: true), append(keyCode, down: false) else { return [] }
        // A key-up carrying Command is still part of the chord. Explicitly
        // release each modifier afterwards so later touch/clicks are unmodified.
        for (code, flag) in modifiers.reversed() {
            activeFlags.subtract(flag)
            guard append(code, down: false, modifier: true) else { return [] }
        }
        return events
    }

    func press(keyCode: CGKeyCode, flags: CGEventFlags) {
        for event in events(keyCode: keyCode, flags: flags) {
            event.post(tap: .cghidEventTap)
        }
    }
}

//
//  YippyWindowController.swift
//  Yippy
//
//  Created by Matthew Davidson on 25/9/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Foundation
import Cocoa
import RxSwift
import RxRelay

class YippyWindowController: NSWindowController {
    
    override func windowDidLoad() {
        super.windowDidLoad()
        
        window?.level = NSWindow.Level(NSWindow.Level.mainMenu.rawValue - 2)
        window?.setAccessibilityIdentifier(Accessibility.identifiers.yippyWindow)
        window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
    
    static func createYippyWindowController() -> YippyWindowController {
        let storyboard = NSStoryboard(name: NSStoryboard.Name("Main"), bundle: nil)
        let identifier = NSStoryboard.SceneIdentifier(stringLiteral: "YippyWindowController")
        guard let windowController = storyboard.instantiateController(withIdentifier: identifier) as? YippyWindowController else {
            fatalError("Failed to load YippyWindowController of type YippyWindowController from the Main storyboard.")
        }
        
        return windowController
    }
    
    private var oldApp: NSRunningApplication?

    var pasteTarget: NSRunningApplication? {
        guard let oldApp, !oldApp.isTerminated,
              oldApp.processIdentifier != NSRunningApplication.current.processIdentifier else { return nil }
        return oldApp
    }
    
    func subscribeTo(toggle: BehaviorRelay<Bool>) -> Disposable {
        return toggle
            .subscribe(onNext: {
                [] in
                if !$0 {
                    self.close()
                    if let oldApp = self.oldApp,
                       oldApp.processIdentifier != NSRunningApplication.current.processIdentifier {
                        oldApp.activate(options: .activateIgnoringOtherApps)
                    }
                    else {
                        NSApp.hide(nil)
                        NSApp.deactivate()
                    }
                }
                else {
                    YippyHistory.cancelPendingPaste()
                    self.oldApp = NSWorkspace.shared.frontmostApplication
                    self.showWindow(nil)
                    self.window?.makeKey()
                    NSApp.activate(ignoringOtherApps: true)
                    if let controller = self.contentViewController as? YippyViewController {
                        self.window?.makeFirstResponder(controller.yippyHistoryView)
                        controller.resetSelected()
                    }
                }
            })
    }
    
    func subscribeFrameTo(position: Observable<PanelPosition>, screenFrame: Observable<NSRect?>) -> Disposable {
        Observable.combineLatest(position, screenFrame.compactMap { $0 }).subscribe(onNext: {
            (position, screenFrame) in
            self.window?.setFrame(position.getFrame(forScreenFrame: screenFrame), display: true)
        })
    }
}

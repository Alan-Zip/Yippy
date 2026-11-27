//
//  YippyHistory.swift
//  Yippy
//
//  Created by Matthew Davidson on 4/10/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Foundation
import Cocoa

@MainActor
final class PasteCoordinator {
    enum Decision { case wait, send, superseded, clipboardChanged, timedOut }
    private var serial = 0
    private var pending: (id: Int, changeCount: Int, deadline: TimeInterval)?

    func begin(changeCount: Int, now: TimeInterval) -> Int {
        serial += 1
        pending = (serial, changeCount, now + 2)
        return serial
    }

    func cancel() { pending = nil }

    func step(id: Int, changeCount: Int, targetIsActive: Bool, now: TimeInterval) -> Decision {
        guard let request = pending, request.id == id else { return .superseded }
        if request.changeCount != changeCount { pending = nil; return .clipboardChanged }
        if now > request.deadline { pending = nil; return .timedOut }
        guard targetIsActive else { return .wait }
        pending = nil
        return .send
    }
}

@MainActor
class YippyHistory {
    private static let pasteCoordinator = PasteCoordinator()
    
    let history: History
    var items: [HistoryItem]
    
    let pasteboard: NSPasteboard
    
    init(history: History, items: [HistoryItem], pasteboard: NSPasteboard = .general) {
        self.history = history
        self.items = items
        self.pasteboard = pasteboard
    }
    
    func preparePaste(_ item: HistoryItem) -> Int? {
        guard writeToPasteboard(item) else { return nil }
        if !item.isPinned, let index = history.items.firstIndex(where: { $0.fsId == item.fsId }) {
            history.moveItem(at: index, to: history.pinnedCount)
        }
        return Self.pasteCoordinator.begin(changeCount: pasteboard.changeCount, now: Date.timeIntervalSinceReferenceDate)
    }

    static func cancelPendingPaste() { pasteCoordinator.cancel() }

    func nextPasteStep(_ request: Int, targetIsActive: Bool, now: TimeInterval = Date.timeIntervalSinceReferenceDate) -> PasteCoordinator.Decision {
        Self.pasteCoordinator.step(id: request, changeCount: pasteboard.changeCount, targetIsActive: targetIsActive, now: now)
    }

    func deliverPaste(_ request: Int, to target: NSRunningApplication) {
        let active = !target.isTerminated && target.isActive &&
            NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier
        switch nextPasteStep(request, targetIsActive: active) {
        case .send:
            guard Helper.isControlGranted() else {
                YippyError(localizedDescription: "Yippy needs Device Control and Data Access permission to paste into other apps.").show(with: .general)
                return
            }
            Helper.pressCommandV()
        case .wait:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { self.deliverPaste(request, to: target) }
        case .superseded:
            break
        case .clipboardChanged:
            YippyError(localizedDescription: "The clipboard changed before Yippy could paste. Please try again.").show(with: .general)
        case .timedOut:
            YippyError(localizedDescription: "Yippy could not return to the destination app. Nothing was pasted.").show(with: .general)
        }
    }

    /// Returns the next item to select
    func delete(selected: Int) -> Int? {
        guard items.indices.contains(selected),
              let historyIndex = history.items.firstIndex(where: { $0.fsId == items[selected].fsId }) else {
            return nil
        }

        let wasMostRecent = !items[selected].isPinned && historyIndex == history.pinnedCount
        history.deleteItem(at: historyIndex)
        if wasMostRecent {
            // If we want to remove this, then we may have to change the `HistoryItem` writingOptions() to not `.promised`, because if something is pasted from history, then deleted, it can no longer satisfy the promise.
            pasteboard.clearContents()
        }
        
        // Assume no selection
        var select: Int? = nil
        // If the deleted item is not the last in the list then keep the selection index the same.
        if selected < items.count - 1 {
            select = selected
        }
        // Otherwise if there is any items left, select the previous item
        else if selected > 0 {
            select = selected - 1
        }
        // No items, select nothing
        else {
            select = nil
        }
        return select
    }
    
    func move(from: Int, to: Int) {
        guard items.indices.contains(from), items.indices.contains(to) else { return }

        let item = items[from]
        guard item.isPinned == items[to].isPinned,
              let sourceIndex = history.items.firstIndex(where: { $0.fsId == item.fsId }),
              let destinationIndex = history.items.firstIndex(where: { $0.fsId == items[to].fsId }) else { return }
        history.moveItem(at: sourceIndex, to: destinationIndex)
        
        if !item.isPinned && destinationIndex == history.pinnedCount {
            writeToPasteboard(item)
        }
    }

    @discardableResult
    private func writeToPasteboard(_ item: HistoryItem) -> Bool {
        // Resolve data before clearing the clipboard: missing cached data must
        // not erase it and then trigger an empty paste.
        guard let pasteboardItem = item.immediatePasteboardItem(for: pasteboard) else { return false }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([pasteboardItem]) else { return false }
        history.recordPasteboardChange(withCount: pasteboard.changeCount)
        return true
    }
}

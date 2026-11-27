//
//  YippyTableView.swift
//  Yippy
//
//  Created by Matthew Davidson on 2/10/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Foundation
import Cocoa

class YippyTableView: NSTableView {
    
    var yippyItems = [HistoryItem]()
    
    var yippyDelegate: YippyTableViewDelegate?
    
    var cellWidth: CGFloat {
        return tableColumns[0].width
    }
    
    var cellHeightsCache = CellHeightsCache()
    
    var isRichText: Bool = true
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        
        commonInit()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        
        commonInit()
    }
    
    private func commonInit() {
        selectionHighlightStyle = .none
        allowsMultipleSelection = false
        
        intercellSpacing = NSSize(width: 40, height: 5)
        setAccessibilityIdentifier(Accessibility.identifiers.yippyTableView)
        
        delegate = self
        dataSource = self
        
        registerForDraggedTypes([HistoryItem.historyItemIdType])
    }
    
    var selected: Int? {
        return self.selectedRowIndexes.first
    }

    var selectedItem: HistoryItem? {
        guard let selected, yippyItems.indices.contains(selected) else { return nil }
        return yippyItems[selected]
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        guard modifiers == .control, event.charactersIgnoringModifiers?.lowercased() == "p",
              let item = selectedItem else {
            super.keyDown(with: event)
            return
        }
        if !event.isARepeat {
            yippyDelegate?.yippyTableView(self, setPinned: !item.isPinned, itemID: item.fsId)
        }
    }
    
    func selectItem(_ i: Int) {
        guard yippyItems.indices.contains(i) else { return }
        let items = IndexSet(arrayLiteral: i)
        selectRowIndexes(items, byExtendingSelection: false)
        scrollRowToVisible(items.first!)
    }
    
    func deselectItem(_ i: Int) {
        deselectRow(i)
    }
    
    func reloadItem(_ i: Int) {
        guard yippyItems.indices.contains(i) else { return }
        reloadData(forRowIndexes: IndexSet(arrayLiteral: i), columnIndexes: IndexSet(arrayLiteral: 0))
    }
    
    func redisplayVisible(yippyItems: [HistoryItem]) {
        let vis = visibleRect
        let range = rows(in: vis)
        for row in range.location..<range.location+range.length where yippyItems.indices.contains(row) {
            guard let cell = view(atColumn: 0, row: row, makeIfNecessary: false) as? YippyItem else { continue }
            cell.setupCell(withYippyTableView: self, forHistoryItem: yippyItems[row], at: row)
        }
    }
    
    func reloadData(_ data: [HistoryItem], isRichText: Bool) {
        yippyItems = data
        self.isRichText = isRichText
        reloadData()
    }
}

extension YippyTableView: NSTableViewDataSource {
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return yippyItems.count
    }
    
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        
        let historyItem = yippyItems[row]
        let itemType = historyItem.getTableViewItemType()
        let cell = tableView.makeView(withIdentifier: itemType.identifier, owner: nil) as? YippyItem ?? itemType.makeItem()
        cell.setupCell(withYippyTableView: self, forHistoryItem: historyItem, at: row)
        if let cell = cell as? NSTableCellView {
            cell.setAccessibilityLabel(itemType.identifier.rawValue)
            cell.identifier = itemType.identifier
        }
        return cell as? NSView
    }
    
    func tableViewSelectionDidChange(_ notification: Notification) {
        if let delegate = yippyDelegate {
            delegate.yippyTableView(self, selectedDidChange: selected)
        }
    }
    
    func tableViewColumnDidResize(_ notification: Notification) {
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<yippyItems.count))
        NSAnimationContext.endGrouping()
        redisplayVisible(yippyItems: yippyItems)
    }
    
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        return yippyItems[row]
    }
    
    override func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        if context == .outsideApplication {
            return NSDragOperation.copy
        }
        else {
            return .move
        }
    }
    
    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        guard dropOperation == .above, reorderRows(for: info, dropRow: row) != nil else { return [] }
        return .move
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard dropOperation == .above, let rows = reorderRows(for: info, dropRow: row),
              let yippyDelegate else { return false }
        yippyDelegate.yippyTableView(self, didMoveItem: rows.source, to: rows.destination)
        return true
    }

    private func reorderRows(for info: NSDraggingInfo, dropRow: Int) -> (source: Int, destination: Int)? {
        guard info.draggingSource as? YippyTableView === self,
              let idString = info.draggingPasteboard.string(forType: HistoryItem.historyItemIdType),
              let id = UUID(uuidString: idString),
              let source = yippyItems.firstIndex(where: { $0.fsId == id }) else { return nil }
        let destination = source < dropRow ? dropRow - 1 : dropRow
        guard source != destination, yippyItems.indices.contains(destination),
              yippyItems[source].isPinned == yippyItems[destination].isPinned else { return nil }
        return (source, destination)
    }
}

extension YippyTableView: NSTableViewDelegate {

    func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge: NSTableView.RowActionEdge) -> [NSTableViewRowAction] {
        guard yippyItems.indices.contains(row) else { return [] }
        let item = yippyItems[row]
        if edge == .trailing {
            let delete = NSTableViewRowAction(style: .regular, title: "Delete") { [weak self, itemID = item.fsId] _, _ in
                guard let self else { return }
                self.rowActionsVisible = false
                self.yippyDelegate?.yippyTableView(self, deleteItemWithID: itemID)
            }
            delete.backgroundColor = .systemRed
            return [delete]
        }

        guard edge == .leading else { return [] }
        let shouldPin = !item.isPinned
        let action = NSTableViewRowAction(style: .regular, title: shouldPin ? "Pin" : "Unpin") { [weak self] _, _ in
            guard let self else { return }
            self.rowActionsVisible = false
            self.yippyDelegate?.yippyTableView(self, setPinned: shouldPin, itemID: item.fsId)
        }
        return [action]
    }
    
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        let historyItem = yippyItems[row]
        let itemType = historyItem.getTableViewItemType()
        
        if let height = cellHeightsCache.cellHeight(forId: historyItem.fsId, withCellIdentifier: itemType.identifier.rawValue, cellWidth: cellWidth, isRichText: isRichText) {
            return height
        }
        
        let height = historyItem.getTableViewItemType().getItemHeight(withYippyTableView: tableView as! YippyTableView, forHistoryItem: historyItem)
        
        cellHeightsCache.storeCellHeight(height, forId: historyItem.fsId, withCellIdentifier: itemType.identifier.rawValue, cellWidth: cellWidth, isRichText: isRichText)
        
        return height
    }
}

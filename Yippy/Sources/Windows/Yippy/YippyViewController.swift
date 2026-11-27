//
//  YippyViewController.swift
//  Yippy
//
//  Created by Matthew Davidson on 26/7/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Cocoa
import HotKey
import RxSwift
import RxRelay
import RxCocoa

struct Results {
    let items: [HistoryItem]
    let isSearchResult: Bool
}

class YippyViewController: NSViewController {
    
    @IBOutlet var yippyHistoryView: YippyTableView!
    
    @IBOutlet var itemGroupScrollView: HorizontalButtonsView!
    @IBOutlet var itemCountLabel: NSTextField!
    
    @IBOutlet var searchBar: NSTextField!
    
    var yippyHistory = YippyHistory(history: State.main.history, items: [])
    
    var searchEngine = SearchEngine(data: [])
    private var searchItems = [HistoryItem]()
    private var searchGeneration = 0
    
    let disposeBag = DisposeBag()
    
    var isPreviewShowing = false
    
    var itemGroups = BehaviorRelay<[String]>(value: ["Clipboard", "Favourites", "Clipboard", "Favourites", "Clipboard", "Favourites"])
    
    var isRichText = Settings.main.showsRichText
    
    let results = BehaviorRelay(value: Results(items: [], isSearchResult: false))
    let selected = BehaviorRelay<Int?>(value: nil)
    private var localReturnKeyMonitor: Any?
    private let restoreButton = NSButton()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        yippyHistoryView.yippyDelegate = self
        yippyHistoryView.target = self
        yippyHistoryView.doubleAction = #selector(pasteClickedRow(_:))
        
        State.main.history.subscribe(onNext: onHistoryChange)
        
        State.main.showsRichText.distinctUntilChanged().subscribe(onNext: onShowsRichText).disposed(by: disposeBag)
        
        itemGroupScrollView.bind(toData: itemGroups.asObservable()).disposed(by: disposeBag)
        itemGroupScrollView.bind(toSelected: BehaviorRelay<Int>(value: 0).asObservable()).disposed(by: disposeBag)
        // TODO: Remove this when implemented
        itemGroupScrollView.constraint(withIdentifier: "height")?.constant = 0
        
        bindResultsAndSelection()
        
        searchBar.delegate = self
        setupRestoreButton()
        
        // TODO: Fix hack to make onAllChange run initially
        selected.accept(1)
        resetSelected()
        
        YippyHotKeys.downArrow.onDown(goToNextItem)
        YippyHotKeys.downArrow.onLong(goToNextItem)
        YippyHotKeys.pageDown.onDown(goToNextItem)
        YippyHotKeys.pageDown.onLong(goToNextItem)
        YippyHotKeys.upArrow.onDown(goToPreviousItem)
        YippyHotKeys.upArrow.onLong(goToPreviousItem)
        YippyHotKeys.pageUp.onDown(goToPreviousItem)
        YippyHotKeys.pageUp.onLong(goToPreviousItem)
        YippyHotKeys.escape.onDown(close)
        YippyHotKeys.ctrlAltCmdLeftArrow.onDown { State.main.panelPosition.accept(.left) }
        YippyHotKeys.ctrlAltCmdRightArrow.onDown { State.main.panelPosition.accept(.right) }
        YippyHotKeys.ctrlAltCmdDownArrow.onDown { State.main.panelPosition.accept(.bottom) }
        YippyHotKeys.ctrlAltCmdUpArrow.onDown { State.main.panelPosition.accept(.top) }
        YippyHotKeys.ctrlDelete.onDown(deleteSelected)
        YippyHotKeys.ctrlSpace.onDown(togglePreview)
        YippyHotKeys.cmdBackslash.onDown(focusSearchBar)
        
        // Paste hot keys
        YippyHotKeys.cmd0.onDown { self.shortcutPressed(key: 0) }
        YippyHotKeys.cmd1.onDown { self.shortcutPressed(key: 1) }
        YippyHotKeys.cmd2.onDown { self.shortcutPressed(key: 2) }
        YippyHotKeys.cmd3.onDown { self.shortcutPressed(key: 3) }
        YippyHotKeys.cmd4.onDown { self.shortcutPressed(key: 4) }
        YippyHotKeys.cmd5.onDown { self.shortcutPressed(key: 5) }
        YippyHotKeys.cmd6.onDown { self.shortcutPressed(key: 6) }
        YippyHotKeys.cmd7.onDown { self.shortcutPressed(key: 7) }
        YippyHotKeys.cmd8.onDown { self.shortcutPressed(key: 8) }
        YippyHotKeys.cmd9.onDown { self.shortcutPressed(key: 9) }
        
        bindHotKeyToYippyWindow(YippyHotKeys.downArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.upArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.escape, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.pageDown, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.pageUp, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlAltCmdLeftArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlAltCmdRightArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlAltCmdDownArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlAltCmdUpArrow, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd0, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd1, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd2, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd3, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd4, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd5, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd6, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd7, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd8, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.cmd9, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlDelete, disposeBag: disposeBag)
        bindHotKeyToYippyWindow(YippyHotKeys.ctrlSpace, disposeBag: disposeBag)
        localReturnKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: handleLocalKeyDown)
        
        searchBar.resignFirstResponder()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        
        isPreviewShowing = false
        resetSelected()
    }
    
    func resetSelected() {
        if !yippyHistoryView.yippyItems.isEmpty {
            selected.accept(0)
            // Reopening a panel can clear AppKit's selection while the relay
            // still contains zero, so distinctUntilChanged emits nothing.
            yippyHistoryView.selectItem(0)
        }
        else {
            selected.accept(nil)
            yippyHistoryView.deselectAll(nil)
        }
        yippyHistoryView.redisplayVisible(yippyItems: yippyHistoryView.yippyItems)
    }

    @discardableResult
    func bindResultsAndSelection() -> Disposable {
        let binding = Observable.combineLatest(results, selected.distinctUntilChanged().withPrevious(startWith: nil))
            .observeOn(MainScheduler.instance)
            .subscribe(onNext: onAllChange)
        binding.disposed(by: disposeBag)
        return binding
    }
    
    func onHistoryChange(_ history: [HistoryItem], change: History.Change) {
        updateRestoreButton()
        updateSearchEngine(items: history)

        let selectionID: UUID?
        switch change {
        case .insert, .move:
            selectionID = yippyHistoryView.selectedItem?.fsId
        case let .pinChanged(itemID):
            selectionID = itemID
            if let row = yippyHistoryView.yippyItems.firstIndex(where: { $0.fsId == itemID }) {
                yippyHistoryView.reloadItem(row)
            }
        default:
            selectionID = nil
        }

        if !searchBar.stringValue.isEmpty {
            runSearch(preserving: selectionID)
        }
        else {
            showResults(Results(items: history, isSearchResult: false), preserving: selectionID)
        }
    }

    private func showResults(_ results: Results, preserving selectionID: UUID?) {
        self.results.accept(results)
        if let selectionID, let row = results.items.firstIndex(where: { $0.fsId == selectionID }) {
            selected.accept(row)
        }
    }
    
    func updateSearchEngine(items: [HistoryItem]) {
        searchItems = items
        searchGeneration += 1
        let searchableItems = items.enumerated().compactMap { index, item -> SearchDocument? in
            guard let plainString = item.getPlainString() else { return nil }
            return SearchDocument(index: index, text: plainString)
        }
        self.searchEngine = SearchEngine(indexedData: searchableItems)
    }
    
    func onAllChange(_ results: Results, _ selected: (Int?, Int?)) {
        if results.items != self.yippyHistory.items {
                if results.isSearchResult {
                    self.itemCountLabel.stringValue = "\(results.items.count) matches"
                }
                else {
                    self.itemCountLabel.stringValue = "\(results.items.count) items"
                }
                
                self.yippyHistory = YippyHistory(
                    history: self.yippyHistory.history, items: results.items, pasteboard: self.yippyHistory.pasteboard
                )
                self.yippyHistoryView.reloadData(self.yippyHistory.items, isRichText: self.isRichText)
            }
        
        // Replace the selection before repainting either row. Clearing the old
        // row first would publish a transient nil selection back to the model.
        if let selected = selected.1 {
            let currentSelection = self.yippyHistoryView.selected
            if currentSelection == nil || currentSelection != selected {
                self.yippyHistoryView.selectItem(selected)
            }
        } else if let previous = selected.0 {
            self.yippyHistoryView.deselectItem(previous)
        }

        if let previous = selected.0 {
            self.yippyHistoryView.reloadItem(previous)
        }
        if let selected = selected.1 {
            self.yippyHistoryView.reloadItem(selected)
            
            if self.isPreviewShowing && self.yippyHistory.items.indices.contains(selected) {
                State.main.previewHistoryItem.accept(self.yippyHistory.items[selected])
            }
        }
    }
    
    func onShowsRichText(_ showsRichText: Bool) {
        isRichText = showsRichText
        yippyHistoryView.reloadData(yippyHistory.items, isRichText: isRichText)
    }
    
    func bindHotKeyToYippyWindow(_ hotKey: YippyHotKey, disposeBag: DisposeBag) {
        State.main.isHistoryPanelShown
            .distinctUntilChanged()
            .subscribe(onNext: { [] in
                hotKey.isPaused = !$0
            })
            .disposed(by: disposeBag)
    }
    
    func goToNextItem() {
        incrementSelected()
    }
    
    func goToPreviousItem() {
        decrementSelected()
    }
    
    func pasteSelected() {
        if let selected = self.yippyHistoryView.selected {
            paste(selected: selected)
        }
    }

    @objc private func pasteClickedRow(_ tableView: NSTableView) {
        paste(selected: tableView.clickedRow)
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard State.main.isHistoryPanelShown.value else {
            return event
        }

        let modifiers = event.modifierFlags.intersection(.recommended)
        guard event.keyCode == Key.return.carbonKeyCode && modifiers.isEmpty else {
            return event
        }

        pasteSelected()
        return nil
    }
    
    func deleteSelected() {
        guard let row = yippyHistoryView.selected else { return }
        deleteItem(at: row)
    }

    private func deleteItem(at row: Int) {
        selected.accept(yippyHistory.delete(selected: row))
        updateRestoreButton()
    }

    @objc func restoreDeletedItem() {
        guard yippyHistory.history.hasRestorableDeletedItems else {
            return
        }

        searchBar.stringValue = ""
        if let restoredIndex = yippyHistory.history.restoreLastDeletedItem() {
            selected.accept(restoredIndex)
        }
        updateRestoreButton()
    }
    
    func close() {
        isPreviewShowing = false
        State.main.isHistoryPanelShown.accept(false)
        State.main.previewHistoryItem.accept(nil)
        resetSelected()
    }
    
    func shortcutPressed(key: Int) {
        paste(selected: key)
    }
    
    func togglePreview() {
        if let selected = yippyHistoryView.selected {
            isPreviewShowing = !isPreviewShowing
            if isPreviewShowing {
                State.main.previewHistoryItem.accept(yippyHistory.items[selected])
            }
            else {
                State.main.previewHistoryItem.accept(nil)
            }
        }
    }
    
    func focusSearchBar() {
        NSApp.activate(ignoringOtherApps: true)
        searchBar.window?.makeFirstResponder(searchBar)
    }
    
    func runSearch(preserving selectionID: UUID? = nil) {
        let items = searchItems
        let generation = searchGeneration
        searchEngine.search(query: searchBar.stringValue, completion: { result in
            guard generation == self.searchGeneration,
                  result.query == SearchQuery.fromRawText(self.searchBar.stringValue) else { return }

            if (result.query.query.isEmpty) {
                self.showResults(Results(items: items, isSearchResult: false), preserving: selectionID)
                return
            }
            
            let matches = result.results.filter { items.indices.contains($0) }.map { items[$0] }
            let pinnedMatches = Set(matches.filter(\.isPinned).map(\.fsId))
            let filteredData = items.prefix(while: \.isPinned).filter { pinnedMatches.contains($0.fsId) }
                + matches.filter { !$0.isPinned }
            self.showResults(Results(items: filteredData, isSearchResult: true), preserving: selectionID)
        })
    }
    
    private func incrementSelected() {
        guard let s = selected.value else {
            if yippyHistory.items.count > 0 {
                selected.accept(0)
            }
            return
        }
        if s < yippyHistory.items.count - 1 {
            selected.accept(s + 1)
        }
    }
    
    private func decrementSelected() {
        guard let s = selected.value else {
            if yippyHistory.items.count > 0 {
                selected.accept(0)
            }
            return
        }
        if s > 0 {
            selected.accept(s - 1)
        }
    }

    private func paste(selected: Int) {
        guard yippyHistoryView.yippyItems.indices.contains(selected) else { return }
        // Snapshot the displayed item before closing can reset selection or
        // publish a new results list. A row number is not a stable identity.
        let item = yippyHistoryView.yippyItems[selected]
        let source = yippyHistory
        guard Helper.isControlGranted() else {
            Controller.main.welcomeWindowController.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard let target = Controller.main.yippyWindowController.pasteTarget else {
            YippyError(localizedDescription: "Select the app you want to paste into, then open Yippy again.").show(with: .general)
            return
        }
        guard let request = source.preparePaste(item) else {
            YippyError(localizedDescription: "This clipboard item could not be loaded. Nothing was pasted.").show(with: .general)
            return
        }
        self.close()
        source.deliverPaste(request, to: target)
    }

    private func setupRestoreButton() {
        guard let container = searchBar.superview else {
            return
        }

        restoreButton.translatesAutoresizingMaskIntoConstraints = false
        restoreButton.title = ""
        restoreButton.image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Restore deleted item")
        restoreButton.imagePosition = .imageOnly
        restoreButton.imageScaling = .scaleProportionallyDown
        restoreButton.bezelStyle = .rounded
        restoreButton.setButtonType(.momentaryPushIn)
        restoreButton.target = self
        restoreButton.action = #selector(restoreDeletedItem)
        restoreButton.toolTip = "Restore deleted item"
        restoreButton.setAccessibilityIdentifier(Accessibility.identifiers.restoreDeletedItemButton)
        restoreButton.setAccessibilityLabel("Restore deleted item")

        container.addSubview(restoreButton)
        deactivateSearchBarTrailingConstraint(in: container)

        NSLayoutConstraint.activate([
            restoreButton.centerYAnchor.constraint(equalTo: searchBar.centerYAnchor),
            restoreButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            restoreButton.widthAnchor.constraint(equalToConstant: 28),
            restoreButton.heightAnchor.constraint(equalToConstant: 28),
            searchBar.trailingAnchor.constraint(equalTo: restoreButton.leadingAnchor, constant: -8),
        ])

        updateRestoreButton()
    }

    private func deactivateSearchBarTrailingConstraint(in container: NSView) {
        for constraint in container.constraints {
            let firstItem = constraint.firstItem as AnyObject?
            let secondItem = constraint.secondItem as AnyObject?
            let touchesSearchTrailing = (
                firstItem === searchBar && constraint.firstAttribute == .trailing
            ) || (
                secondItem === searchBar && constraint.secondAttribute == .trailing
            )
            let touchesContainerTrailing = (
                firstItem === container && constraint.firstAttribute == .trailing
            ) || (
                secondItem === container && constraint.secondAttribute == .trailing
            )

            if touchesSearchTrailing && touchesContainerTrailing {
                constraint.isActive = false
            }
        }
    }

    private func updateRestoreButton() {
        restoreButton.isEnabled = yippyHistory.history.hasRestorableDeletedItems
    }
}

extension YippyViewController: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        runSearch()
    }
}

extension YippyViewController: YippyTableViewDelegate {
    func yippyTableView(_ yippyTableView: YippyTableView, selectedDidChange selected: Int?) {
        guard self.selected.value != selected else { return }
        self.selected.accept(selected)
    }
    
    func yippyTableView(_ yippyTableView: YippyTableView, didMoveItem from: Int, to: Int) {
        selected.accept(from)
        yippyHistory.move(from: from, to: to)
    }

    func yippyTableView(_ yippyTableView: YippyTableView, setPinned isPinned: Bool, itemID: UUID) {
        yippyHistory.history.setPinned(isPinned, itemID: itemID)
    }

    func yippyTableView(_ yippyTableView: YippyTableView, deleteItemWithID itemID: UUID) {
        guard let row = yippyHistory.items.firstIndex(where: { $0.fsId == itemID }) else { return }
        deleteItem(at: row)
    }
}

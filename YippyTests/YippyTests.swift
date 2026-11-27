//
//  YippyTests.swift
//  YippyTests
//
//  Created by Matthew Davidson on 26/7/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import XCTest
import Cocoa
import RxSwift
@testable import Yippy

class YippyTests: XCTestCase {

    override func setUp() {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDown() {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testPerformanceExample() {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

}

final class YippySelectionTests: XCTestCase {
    @MainActor
    private final class Fixture {
        let table = YippyTableView(frame: NSRect(x: 0, y: 0, width: 320, height: 400))
        let controller = YippyViewController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        private var binding: Disposable?
        let items: [HistoryItem]

        init() {
            let cache = HistoryCacheMock()
            items = (0..<4).map { index in
                HistoryItem(unsavedData: [.string: Data("Sample \(index)".utf8)], cache: cache)
            }
            controller.yippyHistory.items = items
            controller.yippyHistoryView = table
            controller.itemCountLabel = NSTextField(labelWithString: "")
            controller.searchBar = NSTextField()
            table.yippyDelegate = controller
            table.addTableColumn(NSTableColumn(identifier: .init("sample")))
            table.reloadData(items, isRichText: false)
            window.contentView = table
            window.makeFirstResponder(table)

            controller.results.accept(Results(items: items, isSearchResult: false))
            binding = controller.bindResultsAndSelection()
            controller.selected.accept(1)
        }

        func stop() { binding?.dispose() }

        func arrow(_ code: CGKeyCode) {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
            event.flags = []
            // Dispatch directly to this offscreen table; never post global keys.
            table.keyDown(with: NSEvent(cgEvent: event)!)
        }

        func assertSelection(_ expected: Int, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(controller.selected.value, expected, file: file, line: line)
            XCTAssertEqual(table.selectedRow, expected, file: file, line: line)
            for row in table.yippyItems.indices {
                let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true)!
                let highlighted = cell.layer?.backgroundColor == NSColor.controlAccentColor.cgColor
                XCTAssertEqual(highlighted, row == expected, "Highlight for row \(row)", file: file, line: line)
            }
        }
    }

    @MainActor
    func testNativeArrowSynchronizesModelAndVisibleHighlight() {
        let fixture = Fixture()
        defer { fixture.stop() }
        fixture.assertSelection(1)
        fixture.arrow(126)
        fixture.assertSelection(0)
    }

    @MainActor
    func testControlPTogglesTheSelectedItemAndUpdatesItsSwipeAction() throws {
        let fixture = Fixture()
        defer { fixture.stop() }
        let files = YippyPasteTests.MemoryFiles()
        let history = History(historyFM: files, cache: HistoryCache(historyFM: files), items: fixture.items)
        fixture.controller.yippyHistory = YippyHistory(history: history, items: fixture.items)
        history.subscribe { [weak controller = fixture.controller] items, change in
            controller?.onHistoryChange(items, change: change)
        }
        let pinKey = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0,
            windowNumber: fixture.window.windowNumber, context: nil,
            characters: "\u{10}", charactersIgnoringModifiers: "p", isARepeat: false, keyCode: 35
        ))

        XCTAssertEqual(fixture.table.tableView(fixture.table, rowActionsForRow: 1, edge: .leading).first?.title, "Pin")
        fixture.table.keyDown(with: pinKey)
        XCTAssertEqual(fixture.table.selectedItem?.fsId, fixture.items[1].fsId)
        fixture.assertSelection(0)
        XCTAssertEqual(fixture.table.tableView(fixture.table, rowActionsForRow: 0, edge: .leading).first?.title, "Unpin")

        fixture.table.keyDown(with: pinKey)
        XCTAssertFalse(fixture.items[1].isPinned)
    }

    @MainActor
    func testSwipeDeleteTargetsTheSwipedItemAndCanBeRestored() throws {
        let fixture = Fixture()
        defer { fixture.stop() }
        let files = YippyPasteTests.MemoryFiles()
        let history = History(historyFM: files, cache: HistoryCache(historyFM: files), items: fixture.items)
        fixture.controller.yippyHistory = YippyHistory(history: history, items: fixture.items)
        history.subscribe { [weak controller = fixture.controller] items, change in
            controller?.onHistoryChange(items, change: change)
        }

        let action = try XCTUnwrap(fixture.table.tableView(fixture.table, rowActionsForRow: 3, edge: .trailing).first)
        XCTAssertEqual(action.title, "Delete")
        XCTAssertEqual(action.backgroundColor, .systemRed)
        XCTAssertEqual(action.style, .regular)
        let swipedItem = fixture.items[3]
        XCTAssertNotEqual(fixture.table.selectedItem?.fsId, swipedItem.fsId)
        fixture.controller.yippyTableView(fixture.table, deleteItemWithID: swipedItem.fsId)
        XCTAssertEqual(history.items.map(\.fsId), fixture.items.prefix(3).map(\.fsId))
        XCTAssertTrue(history.hasRestorableDeletedItems)

        fixture.controller.restoreDeletedItem()
        XCTAssertEqual(history.items.map { $0.getPlainString() }, fixture.items.map { $0.getPlainString() })
    }

    @MainActor
    func testNativeAndHotkeyNavigationStaySynchronized() {
        let fixture = Fixture()
        defer { fixture.stop() }
        for _ in 0..<20 {
            fixture.arrow(126)
            fixture.assertSelection(0)
            fixture.controller.goToNextItem()
            fixture.assertSelection(1)
            fixture.controller.goToPreviousItem()
            fixture.assertSelection(0)
            fixture.arrow(125)
            fixture.assertSelection(1)
        }
    }

    @MainActor
    func testReplacingSelectionDoesNotPublishTransientDeselection() {
        let fixture = Fixture()
        defer { fixture.stop() }
        var changes = [Int?]()
        let observer = fixture.controller.selected.skip(1).subscribe(onNext: { changes.append($0) })
        defer { observer.dispose() }
        fixture.controller.goToNextItem()
        fixture.assertSelection(2)
        XCTAssertEqual(changes, [2])
    }

    @MainActor
    func testNewClipboardItemPreservesTheHighlightedItem() {
        let fixture = Fixture()
        defer { fixture.stop() }
        let item = HistoryItem(unsavedData: [.string: Data("New clip".utf8)], cache: HistoryCacheMock())
        fixture.controller.onHistoryChange([item] + fixture.items, change: .insert(index: 0))
        fixture.assertSelection(2)
        if fixture.table.yippyItems.indices.contains(fixture.table.selectedRow) {
            XCTAssertEqual(fixture.table.yippyItems[fixture.table.selectedRow].fsId, fixture.items[1].fsId)
        }
    }

    @MainActor
    func testFilteredResultsShrinkWithoutLosingSelectionSynchronization() {
        let fixture = Fixture()
        defer { fixture.stop() }
        fixture.controller.results.accept(Results(items: [fixture.items[3]], isSearchResult: true))
        fixture.controller.resetSelected()
        XCTAssertEqual(fixture.controller.selected.value, 0)
        XCTAssertEqual(fixture.table.selectedRow, 0)
    }

    @MainActor
    func testHighlightedItemIsCapturedBeforeClosingResetsSelection() {
        let fixture = Fixture()
        defer { fixture.stop() }
        fixture.assertSelection(1)
        let cell = fixture.table.view(atColumn: 0, row: 1, makeIfNecessary: true) as! YippyItemBaseCellView
        XCTAssertEqual(cell.itemTextView.string, "Sample 1")
        let chosen = fixture.table.selectedItem!
        fixture.controller.resetSelected()
        fixture.assertSelection(0)

        let files = YippyPasteTests.MemoryFiles()
        let history = History(historyFM: files, cache: HistoryCache(historyFM: files), items: fixture.items)
        let board = NSPasteboard(name: .init("YippySelectionTests.paste.\(UUID())"))
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: fixture.items, pasteboard: board)
        XCTAssertNotNil(source.preparePaste(chosen))
        let destination = NSTextView(frame: .zero)
        XCTAssertTrue(destination.readSelection(from: board))
        XCTAssertEqual(destination.string, "Sample 1")
    }

    @MainActor
    func testOpeningReappliesSelectionEvenWhenTheModelAlreadyContainsZero() {
        let fixture = Fixture()
        defer { fixture.stop() }
        fixture.controller.resetSelected()
        fixture.table.yippyDelegate = nil
        fixture.table.deselectAll(nil)
        fixture.table.yippyDelegate = fixture.controller
        XCTAssertEqual(fixture.controller.selected.value, 0)
        XCTAssertEqual(fixture.table.selectedRow, -1)
        fixture.controller.resetSelected()
        fixture.assertSelection(0)
    }
}

final class SearchTests: XCTestCase {
    func testSearchRejectsLooseCrossWordSubsequence() {
        XCTAssertFalse(performSearch(needle: "abc", haystack: "a very boring clip"))
    }

    func testSearchMatchesCaseAndDiacriticInsensitivePhrase() {
        XCTAssertTrue(performSearch(needle: "resume", haystack: "Résumé tips"))
    }

    func testSearchRanksExactPhraseAheadOfAcronymMatches() {
        let engine = SearchEngine(data: [
            "Alpha Beta Cache",
            "abc",
            "Another Basic Clipboard"
        ])

        let results = runSearch(engine, query: "abc")

        XCTAssertEqual(results.first, 1)
        XCTAssertEqual(Set(results), Set([0, 1, 2]))
    }

    func testSearchAllowsMultiTokenMatchesInAnyOrder() {
        let engine = SearchEngine(data: [
            "copy browser url",
            "paste selected item",
            "browser copy settings"
        ])

        XCTAssertEqual(runSearch(engine, query: "browser copy"), [2, 0])
        XCTAssertEqual(runSearch(engine, query: "copy browser"), [0, 2])
    }

    func testSearchEngineReturnsOriginalDocumentIndices() {
        let engine = SearchEngine(indexedData: [
            SearchDocument(index: 0, text: "plain text"),
            SearchDocument(index: 3, text: "needle text")
        ])

        XCTAssertEqual(runSearch(engine, query: "needle"), [3])
    }

    private func runSearch(_ engine: SearchEngine, query: String) -> [Int] {
        let expectation = expectation(description: "Search completes")
        var results = [Int]()

        engine.search(query: query) { result in
            results = result.results
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 1)
        return results
    }
}

final class HistoryRestoreTests: XCTestCase {

    private final class RecordingHistoryFileManager: HistoryFileManager, @unchecked Sendable {
        var deletedItems = [HistoryItem]()
        var insertedIndexes = [Int]()

        override func deleteItem(newHistory: [HistoryItem], deleted: HistoryItem, completionHandler handler: CompletionHandler? = nil) {
            deletedItems.append(deleted)
            handler?(true)
        }

        override func insertItem(newHistory: [HistoryItem], at i: Int, completionHandler handler: CompletionHandler? = nil) {
            insertedIndexes.append(i)
            handler?(true)
        }
    }

    func testRestoreReinsertsDeletedItemAtOriginalIndex() {
        let historyFM = RecordingHistoryFileManager()
        let history = makeHistory(["first", "second", "third"], historyFM: historyFM)

        history.deleteItem(at: 1)

        XCTAssertTrue(history.hasRestorableDeletedItems)
        XCTAssertEqual(history.items.map({ $0.getPlainString() }), ["first", "third"])

        let restoredIndex = history.restoreLastDeletedItem()

        XCTAssertEqual(restoredIndex, 1)
        XCTAssertEqual(history.items.map({ $0.getPlainString() }), ["first", "second", "third"])
        XCTAssertFalse(history.hasRestorableDeletedItems)
        XCTAssertEqual(historyFM.deletedItems.count, 1)
        XCTAssertEqual(historyFM.insertedIndexes, [1])
    }

    func testRestoreBufferKeepsMostRecentFiveDeletedItems() {
        let history = makeHistory((0..<6).map({ "\($0)" }))

        for _ in 0..<6 {
            history.deleteItem(at: 0)
        }

        var restoredValues = [String]()
        while let restoredIndex = history.restoreLastDeletedItem() {
            restoredValues.append(history.items[restoredIndex].getPlainString() ?? "")
        }

        XCTAssertEqual(restoredValues, ["5", "4", "3", "2", "1"])
        XCTAssertNil(history.restoreLastDeletedItem())
    }

    private func makeHistory(_ values: [String], historyFM: HistoryFileManager = RecordingHistoryFileManager()) -> History {
        let cache = HistoryCache(historyFM: historyFM)
        let items = values.map { value in
            HistoryItem(unsavedData: [.string: Data(value.utf8)], cache: cache)
        }

        return History(historyFM: historyFM, cache: cache, items: items)
    }
}

final class YippyPasteTests: XCTestCase {
    fileprivate final class MemoryFiles: HistoryFileManager, @unchecked Sendable {
        override func saveHistoryOrder(history: [HistoryItem], completionHandler: CompletionHandler? = nil) {
            completionHandler?(true)
        }

        override func savePinnedOrder(_ ids: [UUID]) {}

        override func insertItem(newHistory: [HistoryItem], at i: Int, completionHandler: CompletionHandler? = nil) {
            completionHandler?(true)
        }

        override func deleteItem(newHistory: [HistoryItem], deleted: HistoryItem, completionHandler: CompletionHandler? = nil) {
            completionHandler?(true)
        }

        override func moveItem(newHistory: [HistoryItem], from: Int, to: Int, completionHandler: CompletionHandler? = nil) {
            completionHandler?(true)
        }
    }

    @MainActor
    func testPastingAndUnpinningKeepPinnedItemsInOrder() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        history.setPinned(true, itemID: items[1].fsId)
        history.setPinned(true, itemID: items[0].fsId)
        let source = YippyHistory(history: history, items: history.items, pasteboard: board)

        XCTAssertNotNil(source.preparePaste(items[0]))
        XCTAssertEqual(history.items.map(\.fsId), [items[1].fsId, items[0].fsId, items[2].fsId])
        XCTAssertEqual(board.string(forType: .string), "Alpha")

        history.setPinned(false, itemID: items[0].fsId)
        XCTAssertNotNil(source.preparePaste(items[2]))
        XCTAssertEqual(history.items.map(\.fsId), [items[1].fsId, items[2].fsId, items[0].fsId])
        XCTAssertEqual(history.items.map(\.isPinned), [true, false, false])
    }

    @MainActor
    private func fixture() -> (History, [HistoryItem], NSPasteboard) {
        YippyHistory.cancelPendingPaste()
        let files = MemoryFiles()
        let cache = HistoryCache(historyFM: files)
        let items = ["Alpha", "Bravo", "Charlie"].map {
            HistoryItem(unsavedData: [.string: Data($0.utf8)], cache: cache)
        }
        let history = History(historyFM: files, cache: cache, items: items)
        let board = NSPasteboard(name: .init("YippyPasteTests.\(UUID().uuidString)"))
        return (history, items, board)
    }

    @MainActor
    func testFilteredRowPastesAndMovesTheSameItemByIdentity() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: [items[2], items[0]], pasteboard: board)
        XCTAssertNotNil(source.preparePaste(source.items[0]))
        XCTAssertEqual(history.items.first?.fsId, items[2].fsId)
        let destination = NSTextView(frame: .zero)
        XCTAssertTrue(destination.readSelection(from: board))
        XCTAssertEqual(destination.string, "Charlie")
    }

    @MainActor
    func testCapturedItemSurvivesResultsReorderingBeforePaste() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: items, pasteboard: board)
        let chosen = source.items[1]
        source.items.reverse()
        XCTAssertNotNil(source.preparePaste(chosen))
        let destination = NSTextView(frame: .zero)
        XCTAssertTrue(destination.readSelection(from: board))
        XCTAssertEqual(destination.string, "Bravo")
        XCTAssertEqual(history.items.first?.fsId, chosen.fsId)
    }

    @MainActor
    func testMissingDataDoesNotEraseClipboardOrReorderHistory() {
        let (history, _, board) = fixture()
        defer { board.releaseGlobally() }
        board.setString("Keep this clipboard", forType: .string)
        let missing = HistoryItem(fsId: UUID(), types: [.string], cache: HistoryCacheMock())
        let before = history.items.map(\.fsId)
        let source = YippyHistory(history: history, items: [missing], pasteboard: board)
        XCTAssertNil(source.preparePaste(missing))
        XCTAssertEqual(board.string(forType: .string), "Keep this clipboard")
        XCTAssertEqual(history.items.map(\.fsId), before)
    }

    @MainActor
    func testNewPasteSupersedesOldRequestAcrossResultsInstances() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let first = YippyHistory(history: history, items: items, pasteboard: board)
        let old = first.preparePaste(items[0])!
        let second = YippyHistory(history: history, items: items, pasteboard: board)
        let current = second.preparePaste(items[2])!
        XCTAssertEqual(first.nextPasteStep(old, targetIsActive: true), .superseded)
        XCTAssertEqual(second.nextPasteStep(current, targetIsActive: true), .send)
        XCTAssertEqual(second.nextPasteStep(current, targetIsActive: true), .superseded)
        let destination = NSTextView(frame: .zero)
        XCTAssertTrue(destination.readSelection(from: board))
        XCTAssertEqual(destination.string, "Charlie")
    }

    @MainActor
    func testWaitsForTheIntendedDestination() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: items, pasteboard: board)
        let request = source.preparePaste(items[1])!
        XCTAssertEqual(source.nextPasteStep(request, targetIsActive: false), .wait)
        XCTAssertEqual(source.nextPasteStep(request, targetIsActive: true), .send)
    }

    @MainActor
    func testChangedClipboardCannotBePastedByAnOldRequest() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: items, pasteboard: board)
        let request = source.preparePaste(items[1])!
        board.clearContents()
        board.setString("Unrelated newer copy", forType: .string)
        XCTAssertEqual(source.nextPasteStep(request, targetIsActive: true), .clipboardChanged)
        XCTAssertEqual(source.nextPasteStep(request, targetIsActive: true), .superseded)
    }

    @MainActor
    func testReopeningYippyCancelsPendingPaste() {
        let (history, items, board) = fixture()
        defer { board.releaseGlobally() }
        let source = YippyHistory(history: history, items: items, pasteboard: board)
        let request = source.preparePaste(items[0])!
        YippyHistory.cancelPendingPaste()
        XCTAssertEqual(source.nextPasteStep(request, targetIsActive: true), .superseded)
    }

    @MainActor
    func testPasteTimesOutWithoutSendingToAnotherApp() {
        let coordinator = PasteCoordinator()
        let request = coordinator.begin(changeCount: 5, now: 100)
        XCTAssertEqual(coordinator.step(id: request, changeCount: 5, targetIsActive: false, now: 101), .wait)
        XCTAssertEqual(coordinator.step(id: request, changeCount: 5, targetIsActive: false, now: 103), .timedOut)
    }

    func testPasteChordReleasesCommandAfterVKeyUp() {
        let events = KeyPressHelper().events(keyCode: 9, flags: .maskCommand)
        XCTAssertEqual(events.map(\.type), [.flagsChanged, .keyDown, .keyUp, .flagsChanged])
        XCTAssertEqual(events.map { $0.getIntegerValueField(.keyboardEventKeycode) }, [55, 9, 9, 55])
        XCTAssertEqual(events.map(\.flags), [.maskCommand, .maskCommand, .maskCommand, []])
        XCTAssertTrue(events.allSatisfy { $0.getIntegerValueField(.eventSourceStateID) != Int64(CGEventSourceStateID.combinedSessionState.rawValue) })
    }

    func testShortcutReleasesMultipleModifiersInReverseOrder() {
        let events = KeyPressHelper().events(keyCode: 9, flags: [.maskShift, .maskCommand])
        XCTAssertEqual(events.map { $0.getIntegerValueField(.keyboardEventKeycode) }, [56, 55, 9, 9, 55, 56])
        XCTAssertEqual(events.map(\.type), [.flagsChanged, .flagsChanged, .keyDown, .keyUp, .flagsChanged, .flagsChanged])
        XCTAssertEqual(events.map(\.flags), [.maskShift, [.maskShift, .maskCommand], [.maskShift, .maskCommand], [.maskShift, .maskCommand], .maskShift, []])
    }

    func testPlainKeyDoesNotLeaveAnyModifiers() {
        let events = KeyPressHelper().events(keyCode: 9, flags: [])
        XCTAssertEqual(events.map(\.type), [.keyDown, .keyUp])
        XCTAssertTrue(events.allSatisfy { $0.flags.isEmpty })
    }

}

final class YippySearchSnapshotTests: XCTestCase {
    private final class DeferredSearch: SearchEngine, @unchecked Sendable {
        private var handler: ((SearchResult) -> Void)?
        private var query = SearchQuery.fromRawText("")
        init() { super.init(data: []) }
        override func search(query: String, completion: @escaping (SearchResult) -> Void) {
            self.query = SearchQuery.fromRawText(query)
            handler = completion
        }
        func finish(_ indices: [Int]) {
            let result = SearchResult(query: query, items: 2)
            result.finish(with: indices)
            handler?(result)
        }
    }

    @MainActor
    func testSearchUsesTheItemsThatWereActuallySearched() {
        let controller = YippyViewController()
        controller.searchBar = NSTextField(string: "sample")
        let items = ["Sample Alpha", "Sample Bravo"].map {
            HistoryItem(unsavedData: [.string: Data($0.utf8)], cache: HistoryCacheMock())
        }
        controller.updateSearchEngine(items: items)
        let engine = DeferredSearch()
        controller.searchEngine = engine
        controller.runSearch()
        engine.finish([1, 0])
        XCTAssertEqual(controller.results.value.items.map(\.fsId), [items[1].fsId, items[0].fsId])
    }

    @MainActor
    func testOldSearchCannotApplyIndicesToANewerHistory() {
        let controller = YippyViewController()
        controller.searchBar = NSTextField(string: "sample")
        let item = HistoryItem(unsavedData: [.string: Data("Sample".utf8)], cache: HistoryCacheMock())
        controller.updateSearchEngine(items: [item])
        let old = DeferredSearch()
        controller.searchEngine = old
        controller.runSearch()
        controller.updateSearchEngine(items: [])
        old.finish([0])
        XCTAssertTrue(controller.results.value.items.isEmpty)
    }
}

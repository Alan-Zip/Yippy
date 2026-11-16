import XCTest
import Cocoa
import RxSwift
@testable import Yippy

final class ScreenFrameMonitorTests: XCTestCase {
    @MainActor
    func testResolutionChangeRefreshesTheFrameWithoutMovingTheMouse() {
        let notifications = NotificationCenter()
        var frame: NSRect? = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        var frames = [NSRect?]()
        let monitor = ScreenFrameMonitor.frames(notificationCenter: notifications, mouseUpdates: .never()) { frame }
            .subscribe(onNext: { frames.append($0) })
        defer { monitor.dispose() }

        frame = NSRect(x: 0, y: 0, width: 1280, height: 720)
        notifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)

        XCTAssertEqual(frames, [NSRect(x: 0, y: 0, width: 1920, height: 1080), frame])
    }

    @MainActor
    func testMouseUpdatesReadFreshGeometryAndSuppressUnchangedFrames() {
        let updates = PublishSubject<Void>()
        var frame: NSRect? = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        var frames = [NSRect?]()
        let monitor = ScreenFrameMonitor.frames(notificationCenter: NotificationCenter(), mouseUpdates: updates) { frame }
            .subscribe(onNext: { frames.append($0) })
        defer { monitor.dispose() }

        updates.onNext(())
        frame = NSRect(x: -900, y: 100, width: 900, height: 1600)
        updates.onNext(())
        updates.onNext(())

        XCTAssertEqual(frames, [NSRect(x: 0, y: 0, width: 1920, height: 1080), frame])
    }

    @MainActor
    func testTemporarilyMissingDisplayRecoversEvenAtTheSameResolution() {
        let notifications = NotificationCenter()
        let original = NSRect(x: 1920, y: 0, width: 1136, height: 960)
        var frame: NSRect? = original
        var frames = [NSRect?]()
        let monitor = ScreenFrameMonitor.frames(notificationCenter: notifications, mouseUpdates: .never()) { frame }
            .subscribe(onNext: { frames.append($0) })
        defer { monitor.dispose() }

        frame = nil
        notifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        frame = original
        notifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        monitor.dispose()
        frame = .zero
        notifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)

        XCTAssertEqual(frames, [original, nil, original])
    }

    func testAllPanelPositionsUseTheUpdatedDisplayOriginAndLogicalSize() {
        let frame = NSRect(x: -1136, y: 160, width: 1136, height: 960)
        let expected: [PanelPosition: NSRect] = [
            .left: NSRect(x: -1136, y: 160, width: Constants.panel.menuWidth, height: 960),
            .right: NSRect(x: -Constants.panel.menuWidth, y: 160, width: Constants.panel.menuWidth, height: 960),
            .top: NSRect(x: -1136, y: 1120 - Constants.panel.menuHeight, width: 1136, height: Constants.panel.menuHeight),
            .bottom: NSRect(x: -1136, y: 160, width: 1136, height: Constants.panel.menuHeight),
            .centerExtraSmall: NSRect(x: -1136 + 1136.0 / 3, y: 480, width: 1136.0 / 3, height: 320),
            .centerSmall: NSRect(x: -852, y: 400, width: 568, height: 480),
            .centerMedium: NSRect(x: -965.6, y: 304, width: 795.2, height: 672),
            .centerLarge: NSRect(x: -1050.8, y: 232, width: 965.6, height: 816),
            .fullScreen: frame
        ]

        for position in PanelPosition.allCases {
            let actual = position.getFrame(forScreenFrame: frame)
            let expected = expected[position]!
            XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.001, position.title)
            XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.001, position.title)
            XCTAssertEqual(actual.width, expected.width, accuracy: 0.001, position.title)
            XCTAssertEqual(actual.height, expected.height, accuracy: 0.001, position.title)
        }
    }
}

import Cocoa
import RxSwift
import RxCocoa

@MainActor
enum ScreenFrameMonitor {
    static func frames(notificationCenter: NotificationCenter = .default,
                       mouseUpdates: Observable<Void>? = nil,
                       currentFrame: @escaping () -> NSRect?) -> Observable<NSRect?> {
        let displayChanges = notificationCenter.rx
            .notification(NSApplication.didChangeScreenParametersNotification)
            .map { _ in () }
        let mouseUpdates = mouseUpdates ?? Observable<Int>
            .interval(.milliseconds(100), scheduler: MainScheduler.instance)
            .map { _ in () }

        // NSScreen can keep its identity while its frame changes, or be replaced
        // during display reconfiguration. Compare immutable point-space geometry.
        return Observable.merge(displayChanges, mouseUpdates)
            .observeOn(MainScheduler.instance)
            .startWith(())
            .map { currentFrame() }
            .distinctUntilChanged()
    }
}

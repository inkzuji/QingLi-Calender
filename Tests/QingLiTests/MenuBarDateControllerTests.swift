import AppKit
import Combine
import XCTest
import QingLiCore
#if SWIFT_PACKAGE
@testable import QingLi
#endif

@MainActor
final class MenuBarDateControllerTests: XCTestCase {
    func testBackgroundNotificationsRefreshOnMainThread() async {
        let notifications: [(Notification.Name, Bool)] = [
            (.NSCalendarDayChanged, false),
            (.NSSystemClockDidChange, false),
            (.NSSystemTimeZoneDidChange, false),
            (NSApplication.didBecomeActiveNotification, false),
            (NSWorkspace.didWakeNotification, true)
        ]

        for (name, usesWorkspaceCenter) in notifications {
            let notificationCenter = NotificationCenter()
            let workspaceNotificationCenter = NotificationCenter()
            let controller = MenuBarDateController(
                notificationCenter: notificationCenter,
                workspaceNotificationCenter: workspaceNotificationCenter
            )
            let refreshed = expectation(description: "\(name.rawValue) refreshes on the main thread")
            let observation = controller.objectWillChange.sink {
                XCTAssertTrue(Thread.isMainThread)
                refreshed.fulfill()
            }
            let postingCenter = usesWorkspaceCenter ? workspaceNotificationCenter : notificationCenter

            DispatchQueue.global(qos: .userInteractive).async {
                postingCenter.post(name: name, object: nil)
            }

            await fulfillment(of: [refreshed], timeout: 1)
            withExtendedLifetime(observation) {}
        }
    }
}

@MainActor
final class DesktopNavigationTests: XCTestCase {
    func testDesktopStartsAndReopensOnCurrentMonth() async {
        let today = CivilDate(year: 2026, month: 12, day: 31)
        let navigation = DesktopNavigation(today: today)
        XCTAssertEqual(navigation.mode, .month)
        XCTAssertEqual(navigation.selectedDate, today)
        navigation.mode = .year
        navigation.changeMonth(by: -12)
        navigation.page = .subscription
        navigation.overviewYear = 2023
        let next = CivilDate(year: 2027, month: 1, day: 1)
        navigation.refreshToday(next)
        navigation.resetForNextOpen()
        XCTAssertEqual(navigation.page, .calendar)
        XCTAssertEqual(navigation.mode, .month)
        XCTAssertEqual(navigation.selectedDate, next)
        XCTAssertEqual(navigation.overviewYear, next.year)
    }

    func testNewYearFollowsTodayButKeepsManualSelection() async {
        let last = CivilDate(year: 2026, month: 12, day: 31)
        let next = CivilDate(year: 2027, month: 1, day: 1)
        let navigation = DesktopNavigation(today: last)
        navigation.refreshToday(next)
        XCTAssertEqual(navigation.selectedDate, next)
        XCTAssertEqual(navigation.overviewYear, 2027)
        navigation.select(last)
        navigation.overviewYear = 2025
        navigation.refreshToday(CivilDate(year: 2027, month: 1, day: 2))
        XCTAssertEqual(navigation.selectedDate, last)
        XCTAssertEqual(navigation.overviewYear, 2025)
    }

    func testYearNavigationKeepsSelectionWhenSwitchingToMonth() async {
        let navigation = DesktopNavigation()
        navigation.select(CivilDate(year: 2024, month: 2, day: 29))
        navigation.mode = .year
        navigation.changeMonth(by: 12)
        XCTAssertEqual(navigation.mode, .year)
        navigation.mode = .month
        XCTAssertEqual(navigation.selectedDate, CivilDate(year: 2025, month: 2, day: 28))
        navigation.changeMonth(by: -1)
        XCTAssertEqual(navigation.selectedDate, CivilDate(year: 2025, month: 1, day: 28))
    }
}

import AppKit
import SwiftUI
import QingLiCore

@main
struct QingLiApp: App {
    @NSApplicationDelegateAdaptor(QingLiAppDelegate.self) private var appDelegate
    @StateObject private var navigation = DesktopNavigation()
    @StateObject private var holidayData = HolidayDataController()
    @StateObject private var menuBarDate = MenuBarDateController()

    var body: some Scene {
        Window("清历", id: DesktopNavigation.windowID) {
            DesktopCalendarView(navigation: navigation, holidayData: holidayData, appDelegate: appDelegate)
                .onReceive(menuBarDate.$today.removeDuplicates()) { today in
                    navigation.refreshToday(today)
                    appDelegate.updateDockIcon(day: today.day)
                }
        }
        .defaultSize(width: 1200, height: 865)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            QingLiCalendarView(holidayData: holidayData, dateController: menuBarDate)
        } label: {
            Image(nsImage: CalendarIconRenderer.menuBar(day: menuBarDate.today.day))
                .renderingMode(.original)
                .accessibilityLabel("清历，\(menuBarDate.today.day)日")
        }
        .menuBarExtraStyle(.window)
    }
}

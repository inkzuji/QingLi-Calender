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
                .onReceive(menuBarDate.$today) { navigation.refreshToday($0) }
        }
        .defaultSize(width: 1200, height: 865)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            QingLiCalendarView(holidayData: holidayData, dateController: menuBarDate)
        } label: {
            Label {
                Text("\(menuBarDate.today.day)")
            } icon: {
                Image(nsImage: QingLiIcon.menuBar)
                    .renderingMode(.original)
            }
            .accessibilityLabel("清历，\(menuBarDate.today.day)日")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
enum QingLiIcon {
    static let application: NSImage = {
        #if SWIFT_PACKAGE
        return image("AppIcon.appiconset/icon_1024.png") ?? NSApp.applicationIconImage
        #else
        return NSImage(named: "AppIcon") ?? NSApp.applicationIconImage
        #endif
    }()

    static let menuBar: NSImage = {
        #if SWIFT_PACKAGE
        let resource = image("MenuBarIcon.imageset/icon_44.png")
        #else
        let resource = NSImage(named: "MenuBarIcon")
        #endif
        let icon = (resource ?? application).copy() as! NSImage
        icon.size = NSSize(width: 22, height: 22)
        icon.isTemplate = false
        return icon
    }()

    #if SWIFT_PACKAGE
    private static func image(_ path: String) -> NSImage? {
        guard let root = Bundle.module.resourceURL else { return nil }
        return NSImage(contentsOf: root.appendingPathComponent("Assets.xcassets/" + path))
    }
    #endif
}

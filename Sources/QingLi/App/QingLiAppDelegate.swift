import AppKit

@MainActor
final class QingLiAppDelegate: NSObject, NSApplicationDelegate {
    private weak var desktopWindow: NSWindow?
    private var reopenDesktop: (() -> Void)?
    private weak var navigation: DesktopNavigation?

    func attachDesktop(_ window: NSWindow, navigation: DesktopNavigation, reopen: @escaping () -> Void) {
        guard desktopWindow !== window else { return }
        desktopWindow = window
        self.navigation = navigation
        reopenDesktop = reopen
        NotificationCenter.default.addObserver(self, selector: #selector(desktopWillClose(_:)),
                                                name: NSWindow.willCloseNotification, object: window)
        updateDockIcon(day: navigation.today.day)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func updateDockIcon(day: Int) {
        guard desktopWindow != nil else { return }
        NSApp.applicationIconImage = CalendarIconRenderer.dock(day: day)
    }

    @objc private func desktopWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === desktopWindow else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
        desktopWindow = nil
        navigation?.resetForNextOpen()
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = desktopWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            return false
        }
        guard let reopenDesktop else { return true }
        reopenDesktop()
        return false
    }
}

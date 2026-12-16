import QingLiCore
import SwiftUI

@MainActor
final class DesktopNavigation: ObservableObject {
    enum Page: String {
        case calendar = "日历"
        case holidays = "全年休班"
        case subscription = "节假日订阅"

        var breadcrumb: String {
            switch self {
            case .calendar: rawValue
            case .holidays: "浏览 / \(rawValue)"
            case .subscription: "设置 / \(rawValue)"
            }
        }
    }

    enum CalendarMode: String, CaseIterable {
        case year = "年"
        case month = "月"
    }

    static let windowID = "qingli-desktop"
    @Published var page: Page = .calendar
    @Published var mode: CalendarMode = .month
    @Published private(set) var today: CivilDate
    @Published private(set) var selectedDate: CivilDate
    @Published var overviewYear: Int

    init(today: CivilDate = QingLiSupportedDates.today()) {
        self.today = today
        selectedDate = today
        overviewYear = today.year
    }

    func resetForNextOpen() {
        select(today)
        overviewYear = today.year
    }

    func refreshToday(_ date: CivilDate) {
        guard date != today else { return }
        if selectedDate == today { selectedDate = date }
        if overviewYear == today.year && date.year != today.year { overviewYear = date.year }
        today = date
    }

    func changeMonth(by amount: Int) {
        guard let date = CalendarEngine().addingMonths(amount, to: selectedDate, limitedTo: QingLiSupportedDates.range) else { return }
        selectedDate = date
    }

    func select(_ date: CivilDate) {
        selectedDate = date
        mode = .month
        page = .calendar
    }
}

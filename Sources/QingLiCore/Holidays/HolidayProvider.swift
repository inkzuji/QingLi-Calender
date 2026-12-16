import Foundation
import CryptoKit
import OSLog

public enum HolidayKind: String, Codable, Sendable {
    case holiday
    case adjustedWorkday

    public var label: String { self == .holiday ? "休" : "班" }
    public var accessibilityLabel: String { self == .holiday ? "法定放假日" : "调休补班日" }
}

public struct HolidayRecord: Codable, Hashable, Sendable {
    public let date: CivilDate
    public let name: String
    public let kind: HolidayKind

    public init(date: CivilDate, name: String, kind: HolidayKind) {
        self.date = date
        self.name = name
        self.kind = kind
    }
}

public struct HolidayNotice: Codable, Hashable, Sendable {
    public let year: Int
    public let title: String
    public let publishedAt: String
    public let sourceURL: URL
}

public struct HolidayYearSource: Codable, Hashable, Sendable {
    public let name: String
    public let requestURL: URL?
    public let finalURL: URL?
    public let downloadedAt: Date?
    public let importedAt: Date?
    public let officialNotice: HolidayNotice?

    public init(
        name: String,
        requestURL: URL? = nil,
        finalURL: URL? = nil,
        downloadedAt: Date? = nil,
        importedAt: Date? = nil,
        officialNotice: HolidayNotice? = nil
    ) {
        self.name = name
        self.requestURL = requestURL
        self.finalURL = finalURL
        self.downloadedAt = downloadedAt
        self.importedAt = importedAt
        self.officialNotice = officialNotice
    }
}

public struct HolidayDataset: Codable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case storedSchemaVersion = "schemaVersion"
        case storedRevision = "revision"
        case storedYearSources = "yearSources"
        case legacyVersion = "version"
        case legacyNotices = "notices"
        case coveredYears, records, lastUpdatedAt
    }

    private let storedSchemaVersion: Int?
    private let storedRevision: String?
    private let storedYearSources: [Int: HolidayYearSource]?
    private let legacyVersion: String?
    private let legacyNotices: [HolidayNotice]?
    public let coveredYears: [Int]
    public let records: [HolidayRecord]
    public let lastUpdatedAt: Date?
    public var schemaVersion: Int { storedSchemaVersion ?? 1 }

    public var version: String {
        (schemaVersion == 1 ? legacyVersion : storedRevision) ?? ""
    }

    public var revision: String {
        guard schemaVersion == 1 else { return version }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(self) else { return version }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public var notices: [HolidayNotice] {
        if schemaVersion == 1 { return legacyNotices ?? [] }
        return coveredYears.compactMap { storedYearSources?[$0]?.officialNotice }
    }

    public var yearSources: [Int: HolidayYearSource] {
        guard schemaVersion == 1 else { return storedYearSources ?? [:] }
        let sources = notices.map { notice in
            let source: HolidayYearSource
            if (try? ICloudHolidayCalendarURL.validate(notice.sourceURL)) != nil {
                // 旧格式将下载日放在公告发布日期中。迁移时保留来源，时间留空。
                source = HolidayYearSource(name: notice.title, requestURL: ICloudHolidayCalendarUpdater.calendarURL)
            } else {
                source = HolidayYearSource(name: "内置 · 国务院通知", officialNotice: notice)
            }
            return (notice.year, source)
        }
        return Dictionary(sources, uniquingKeysWith: { first, _ in first })
    }

    init(version: String, coveredYears: [Int], notices: [HolidayNotice], records: [HolidayRecord]) {
        storedSchemaVersion = nil
        storedRevision = nil
        storedYearSources = nil
        legacyVersion = version
        legacyNotices = notices
        self.coveredYears = coveredYears
        self.records = records
        lastUpdatedAt = nil
    }

    public init(
        revision: String,
        coveredYears: [Int],
        records: [HolidayRecord],
        yearSources: [Int: HolidayYearSource],
        lastUpdatedAt: Date?
    ) {
        storedSchemaVersion = 2
        storedRevision = revision
        storedYearSources = yearSources
        legacyVersion = nil
        legacyNotices = nil
        self.coveredYears = coveredYears
        self.records = records
        self.lastUpdatedAt = lastUpdatedAt
    }

    static func effective(years: [Int], records: [HolidayRecord], sources: [Int: HolidayYearSource],
                          lastUpdatedAt: Date?) throws -> HolidayDataset {
        // 只散列生效内容，排除文件自身的 revision 以及被订阅覆盖的资源。
        let effective = HolidayDataset(revision: "", coveredYears: years, records: records,
                                       yearSources: sources, lastUpdatedAt: lastUpdatedAt)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let digest = SHA256.hash(data: try encoder.encode(effective))
        return HolidayDataset(revision: digest.map { String(format: "%02x", $0) }.joined(), coveredYears: years,
                              records: records, yearSources: sources, lastUpdatedAt: lastUpdatedAt)
    }

    func migrated() -> HolidayDataset {
        guard schemaVersion == 1 else { return self }
        return HolidayDataset(
            revision: revision,
            coveredYears: coveredYears,
            records: records,
            yearSources: yearSources,
            lastUpdatedAt: nil
        )
    }
}

public protocol HolidayProviding: Sendable {
    func holiday(on date: CivilDate) -> HolidayRecord?
    func isCovered(year: Int) -> Bool
    func notice(for year: Int) -> HolidayNotice?
}

public struct HolidayProvider: HolidayProviding, Sendable {
    private let dataset: HolidayDataset

    public var holidayDataset: HolidayDataset { dataset }
    private let lookup: [CivilDate: HolidayRecord]

    public init(dataset: HolidayDataset) {
        self.dataset = dataset
        self.lookup = Dictionary(uniqueKeysWithValues: dataset.records.map { ($0.date, $0) })
    }

    public init() throws {
        try self.init(bundle: qingLiCoreBundle)
    }

    init(store: any HolidayDatasetStoring) throws {
        try self.init(bundle: qingLiCoreBundle, store: store)
    }

    private static let logger = Logger(subsystem: "com.qingli.app", category: "HolidayResources")

    public init(bundle: Bundle, store: (any HolidayDatasetStoring)? = nil) throws {
        let resolvedStore = store ?? (try? HolidayDatasetStore.appGroup())
        let cached = try? resolvedStore?.loadCached()
        let bundled: HolidayDataset
        do {
            bundled = try Self.loadAnnualFiles(in: Self.resourceDirectory(in: bundle)) { file, error in
                Self.logger.error("跳过无效年度文件 \(file, privacy: .public)：\(String(describing: error))")
            }
        } catch {
            Self.logger.error("内置节假日加载失败：\(String(describing: error))")
            guard let cached else { throw error }
            self.init(dataset: cached)
            return
        }
        self.init(dataset: try cached.map { try Self.merge(cached: $0, bundled: bundled) } ?? bundled)
    }

    static func resourceDirectory(in bundle: Bundle = qingLiCoreBundle) throws -> URL {
        guard let directory = bundle.url(forResource: "Holidays", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return directory
    }

    // 资源测试默认严格校验。运行时由调用方记录错误并跳过损坏的年份。
    static func loadAnnualFiles(in directory: URL, onInvalid: ((String, Error) -> Void)? = nil) throws -> HolidayDataset {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var annual = [HolidayDataset]()
        for url in files {
            do {
                let data = try JSONDecoder().decode(HolidayDataset.self, from: Data(contentsOf: url))
                try HolidayDatasetValidator.validate(data)
                guard let year = QingLiSupportedDates.year(from: url.deletingPathExtension().lastPathComponent),
                      data.coveredYears == [year], let notice = data.notices.first, !data.records.isEmpty else {
                    throw HolidayUpdateError.invalidDataset("年度文件与数据不一致：\(url.lastPathComponent)")
                }
                try HolidayOfficialURL.validateGovernmentNotice(notice.sourceURL)
                annual.append(data)
            } catch {
                guard let onInvalid else { throw error }
                onInvalid(url.lastPathComponent, error)
            }
        }
        guard let latest = annual.last else { throw HolidayUpdateError.invalidDataset("没有有效的内置年度数据") }
        return HolidayDataset(version: latest.version, coveredYears: annual.flatMap(\.coveredYears),
                              notices: annual.flatMap(\.notices), records: annual.flatMap(\.records))
    }

    /// 新版公告替换历史内置安排。订阅、自定义及无法确认来源的年份按整年保留。
    static func merge(cached: HolidayDataset, bundled: HolidayDataset) throws -> HolidayDataset {
        let cachedSources = cached.yearSources
        let useBundled = Set(bundled.coveredYears.filter { year in
            guard let source = cachedSources[year] else { return true }
            return source.officialNotice != nil && source.requestURL == nil && source.importedAt == nil
        })
        let years = Set(cached.coveredYears).union(useBundled).sorted()
        let records = (cached.records.filter { !useBundled.contains($0.date.year) }
            + bundled.records.filter { useBundled.contains($0.date.year) }).sorted { $0.date < $1.date }
        if cached.schemaVersion == 1 {
            let notices = cached.notices.filter { !useBundled.contains($0.year) }
                + bundled.notices.filter { useBundled.contains($0.year) }
            return HolidayDataset(version: cached.version, coveredYears: years,
                                  notices: notices.sorted { $0.year < $1.year }, records: records)
        }
        var sources = cachedSources
        let official = bundled.yearSources
        for year in useBundled { sources[year] = official[year] }
        return try HolidayDataset.effective(years: years, records: records, sources: sources, lastUpdatedAt: cached.lastUpdatedAt)
    }

    public func holiday(on date: CivilDate) -> HolidayRecord? { lookup[date] }
    public func isCovered(year: Int) -> Bool { dataset.coveredYears.contains(year) }
    public func notice(for year: Int) -> HolidayNotice? { dataset.yearSources[year]?.officialNotice }
}

private final class QingLiCoreBundleToken {}

private let qingLiCoreBundle: Bundle = {
    #if SWIFT_PACKAGE
    return .module
    #else
    return Bundle(for: QingLiCoreBundleToken.self)
    #endif
}()

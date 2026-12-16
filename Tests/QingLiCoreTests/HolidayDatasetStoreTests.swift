import Foundation
import Testing
@testable import QingLiCore

@Suite("共享节假日缓存")
struct HolidayDatasetStoreTests {
    @Test("旧缓存只读迁移，确认后原子保存数据和逐年来源")
    func migratesLegacyCacheAndPreservesIt() throws {
        let files = try makeFiles()
        defer { try? FileManager.default.trashItem(at: files.directory, resultingItemURL: nil) }
        let legacy = legacyDataset()
        let legacyBytes = try JSONEncoder().encode(legacy)
        try legacyBytes.write(to: files.legacyURL)

        let loaded = try #require(try files.store.loadCached())
        let migratedApple = try #require(loaded.yearSources[2027])
        #expect(loaded.records == legacy.records)
        #expect(loaded.revision == legacy.revision)
        #expect(migratedApple.requestURL == ICloudHolidayCalendarUpdater.calendarURL)
        #expect(migratedApple.officialNotice == nil)
        #expect(migratedApple.downloadedAt == nil)
        #expect(migratedApple.importedAt == nil)
        #expect(!FileManager.default.fileExists(atPath: files.store.fileURL.path))

        let url = try #require(URL(string: "https://example.com/holidays"))
        let source = HolidayYearSource(
            name: "自定义订阅",
            requestURL: url,
            finalURL: url,
            downloadedAt: Date(timeIntervalSince1970: 100),
            importedAt: Date(timeIntervalSince1970: 200)
        )
        let current = HolidayDataset(
            revision: "confirmed",
            coveredYears: loaded.coveredYears,
            records: loaded.records,
            yearSources: [2027: migratedApple, 2028: source],
            lastUpdatedAt: source.importedAt
        )
        try files.store.save(current)

        let reloaded = try #require(try files.store.loadCached())
        #expect(reloaded.schemaVersion == 2)
        #expect(reloaded.revision == current.revision)
        #expect(reloaded.records == current.records)
        #expect(reloaded.yearSources == current.yearSources)
        #expect(reloaded.lastUpdatedAt == current.lastUpdatedAt)
        #expect(try Data(contentsOf: files.legacyURL) == legacyBytes)
    }

    @Test("单年 V2 订阅整年优先，读取时只补齐缺失的内置年份且不写回")
    func supplementsMissingYearsWithoutOverwritingSubscription() throws {
        let files = try makeFiles()
        defer { try? FileManager.default.trashItem(at: files.directory, resultingItemURL: nil) }
        let store = files.store
        let bundled = try HolidayProvider(store: store).holidayDataset
        let year = 2026
        let overlap = try #require(bundled.records.first { $0.date.year == year })
        let omitted = try #require(bundled.records.first { $0.date.year == year && $0.date != overlap.date })
        let subscribed = HolidayRecord(date: overlap.date, name: "订阅假期", kind: .holiday)
        let url = try #require(URL(string: "https://example.com/holidays.ics"))
        let source = HolidayYearSource(
            name: "自定义订阅",
            requestURL: url,
            finalURL: url,
            downloadedAt: Date(timeIntervalSince1970: 100),
            importedAt: Date(timeIntervalSince1970: 200)
        )
        let cached = HolidayDataset(
            revision: "subscription-2026",
            coveredYears: [year],
            records: [subscribed],
            yearSources: [year: source],
            lastUpdatedAt: source.importedAt
        )
        try store.save(cached)
        let originalBytes = try Data(contentsOf: store.fileURL)

        let provider = try HolidayProvider(store: store)
        let merged = provider.holidayDataset
        #expect(merged.coveredYears == bundled.coveredYears)
        #expect(merged.records.filter { $0.date.year == year } == [subscribed])
        #expect(provider.holiday(on: subscribed.date) == subscribed)
        #expect(provider.holiday(on: omitted.date) == nil)
        #expect(merged.yearSources[year] == source)
        #expect(merged.lastUpdatedAt == cached.lastUpdatedAt)
        let missingYears = bundled.coveredYears.filter { $0 != year }
        #expect(!missingYears.isEmpty)
        for missingYear in missingYears {
            let expected = bundled.records.filter { $0.date.year == missingYear }
            let sample = try #require(expected.first)
            #expect(provider.holiday(on: sample.date) == sample)
            #expect(merged.records.filter { $0.date.year == missingYear } == expected)
            #expect(merged.yearSources[missingYear] == bundled.yearSources[missingYear])
        }
        let reloaded = try HolidayProvider(store: store).holidayDataset
        #expect(reloaded.revision == merged.revision)
        #expect(try Data(contentsOf: store.fileURL) == originalBytes)
    }

    @Test("无效 V2 缓存回退到旧缓存，无效旧缓存回退到内置数据")
    func fallsBackFromInvalidCaches() throws {
        let files = try makeFiles()
        defer { try? FileManager.default.trashItem(at: files.directory, resultingItemURL: nil) }
        let legacy = legacyDataset()
        try JSONEncoder().encode(legacy).write(to: files.legacyURL)
        let invalid = HolidayDataset(
            revision: "invalid",
            coveredYears: legacy.coveredYears,
            records: legacy.records,
            yearSources: [2027: try #require(legacy.yearSources[2027])],
            lastUpdatedAt: nil
        )
        try JSONEncoder().encode(invalid).write(to: files.store.fileURL)
        #expect(try files.store.loadCached()?.schemaVersion == 1)

        let unknown = HolidayNotice(
            year: 2027,
            title: "未知来源",
            publishedAt: "2026-11-12",
            sourceURL: try #require(URL(string: "https://example.com"))
        )
        try JSONEncoder().encode(legacyDataset(replacingNotice: unknown)).write(to: files.legacyURL)
        let bundled = try HolidayProvider(store: files.store)
        #expect(bundled.isCovered(year: 2025) && bundled.isCovered(year: 2026))
        #expect(bundled.notice(for: 2025)?.publishedAt == "2024-11-12")
    }

    @Test("所有随包年度文件必须通过严格校验")
    func validatesEveryBundledYear() throws {
        let directory = try HolidayProvider.resourceDirectory()
        let dataset = try HolidayProvider.loadAnnualFiles(in: directory)
        try HolidayDatasetValidator.validate(dataset)
    }

    @Test("损坏年份严格校验失败，运行时保留其他年份")
    func isolatesInvalidYear() throws {
        let files = try makeFiles()
        defer { try? FileManager.default.trashItem(at: files.directory, resultingItemURL: nil) }
        for year in [2030, 2032] {
            try JSONEncoder().encode(official(year)).write(to: files.directory.appendingPathComponent("\(year).json"))
        }
        try Data("{".utf8).write(to: files.directory.appendingPathComponent("2031.json"))
        #expect(throws: DecodingError.self) { try HolidayProvider.loadAnnualFiles(in: files.directory) }
        var skipped = [String]()
        let result = try HolidayProvider.loadAnnualFiles(in: files.directory) { file, _ in skipped.append(file) }
        #expect(skipped == ["2031.json"])
        #expect(result.coveredYears == [2030, 2032])
    }

    @Test("新版公告整年替换旧公告，其他年份和已导入订阅保持原样")
    func refreshesOfficialOnly() throws {
        let old = official(2030)
        let newer = official(2030, day: 2)
        let legacy = try HolidayProvider.merge(cached: old, bundled: newer)
        #expect(legacy.records == newer.records)
        #expect(legacy.revision != old.revision)
        let cached = old.migrated()
        let original = try HolidayProvider.merge(cached: cached, bundled: old)
        let corrected = try HolidayProvider.merge(cached: cached, bundled: newer)
        #expect(corrected.records == newer.records)
        #expect(corrected.revision != original.revision)
        let saved = try JSONDecoder().decode(HolidayDataset.self, from: JSONEncoder().encode(corrected))
        #expect(try HolidayProvider.merge(cached: saved, bundled: newer).revision == corrected.revision)
        let extended = try HolidayProvider.merge(cached: cached, bundled: official(2031))
        #expect(extended.coveredYears == [2030, 2031])
        #expect(extended.records.contains(old.records[0]))
        let subscribed = legacyDataset().migrated()
        let first = try HolidayProvider.merge(cached: subscribed, bundled: official(2027))
        let second = try HolidayProvider.merge(cached: subscribed, bundled: official(2027, day: 2))
        #expect(first.revision == second.revision)
        #expect(second.records == subscribed.records)
        #expect(second.yearSources == subscribed.yearSources)
    }

    private func official(_ year: Int, day: Int = 1) -> HolidayDataset {
        let notice = HolidayNotice(year: year, title: "测试公告", publishedAt: "2029-12-01",
                                   sourceURL: URL(string: "https://www.gov.cn/zhengce/zhengceku/content_123.htm")!)
        let record = HolidayRecord(date: CivilDate(year: year, month: 1, day: day), name: "元旦", kind: .holiday)
        return HolidayDataset(version: "\(year).1", coveredYears: [year], notices: [notice], records: [record])
    }

    private func makeFiles() throws -> (directory: URL, legacyURL: URL, store: HolidayDatasetStore) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyURL = directory.appendingPathComponent(HolidayDatasetStore.legacyFilename)
        let store = HolidayDatasetStore(
            fileURL: directory.appendingPathComponent(HolidayDatasetStore.filename),
            legacyFileURL: legacyURL
        )
        return (directory, legacyURL, store)
    }

    private func legacyDataset(replacingNotice notice: HolidayNotice? = nil) -> HolidayDataset {
        let years = [2027, 2028]
        let notices = years.map { year in
            if let notice, notice.year == year { return notice }
            return HolidayNotice(
                year: year,
                title: "iCloud 中国大陆节假日日历",
                publishedAt: "2026-11-12",
                sourceURL: ICloudHolidayCalendarUpdater.calendarURL
            )
        }
        return HolidayDataset(
            version: "2028.1",
            coveredYears: years,
            notices: notices,
            records: years.map { year in
                HolidayRecord(date: CivilDate(year: year, month: 1, day: 1), name: "元旦", kind: .holiday)
            }
        )
    }
}

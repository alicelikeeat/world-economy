import Foundation
import SwiftUI

@MainActor
final class DataStore: ObservableObject {
    @Published private(set) var dataset: EconomyDataset = .empty
    @Published private(set) var isRefreshing = false
    @Published private(set) var progress: Double = 0
    @Published var lastError: String?

    private var index: [String: [String: [Observation]]] = [:]
    private let service = WorldBankService()

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("economy-cache.json")
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
    }()

    init() {
        if let cached = Self.load(from: Self.cacheURL) {
            apply(cached)
        } else {
            apply(Self.bundled())
        }
    }

    // MARK: 读取

    func series(_ countryID: String, _ indicatorID: String) -> [Observation] {
        index[countryID]?[indicatorID] ?? []
    }

    func series(_ country: Country, _ indicator: Indicator) -> [Observation] {
        series(country.id, indicator.id)
    }

    func latest(_ country: Country, _ indicator: Indicator) -> Observation? {
        series(country, indicator).last
    }

    func value(_ country: Country, _ indicator: Indicator, year: Int) -> Double? {
        series(country, indicator).first { $0.year == year }?.value
    }

    /// 某指标在所有经济体中的最新值（每个国家取自己的最新年份）
    func latestValues(_ indicator: Indicator, includeAggregates: Bool = false) -> [CountryValue] {
        let pool = includeAggregates ? Country.all : Country.economies
        return pool.compactMap { c in latest(c, indicator).map { CountryValue(country: c, obs: $0) } }
    }

    var seriesCount: Int { index.values.reduce(0) { $0 + $1.count } }
    var hasData: Bool { seriesCount > 0 }

    // MARK: 刷新

    func refreshIfStale() async {
        let stale: Bool
        if dataset.isSample { stale = true }
        else if let d = dataset.updatedAt { stale = Date().timeIntervalSince(d) > 7 * 24 * 3600 }
        else { stale = true }
        if stale { await refresh(silent: true) }
    }

    func refresh(silent: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        progress = 0
        if !silent { lastError = nil }
        defer { isRefreshing = false }

        let codes = Country.all.map(\.id)
        let indicators = Indicator.all
        var merged = dataset.series
        var successes = 0
        var failures: [String] = []
        let service = self.service

        await withTaskGroup(of: (String, [String: [[Double]]]?).self) { group in
            for ind in indicators {
                group.addTask {
                    let r = try? await service.fetch(indicator: ind.id, countries: codes)
                    return (ind.id, r)
                }
            }
            var done = 0
            for await (id, result) in group {
                done += 1
                progress = Double(done) / Double(indicators.count)
                if let result, !result.isEmpty {
                    successes += 1
                    for (code, pairs) in result {
                        merged[code, default: [:]][id] = pairs
                    }
                } else {
                    failures.append(Indicator.with(id: id)?.shortName ?? id)
                }
            }
        }

        if successes == 0 {
            lastError = "无法连接世界银行数据服务，继续使用\(dataset.isSample ? "内置示例" : "本地缓存")数据。"
            return
        }
        var updated = dataset
        updated.series = merged
        updated.updatedAt = Date()
        updated.isSample = false
        updated.source = "World Bank Open Data（实时）"
        apply(updated)
        save()
        lastError = failures.isEmpty ? nil : "部分指标未能更新：\(failures.joined(separator: "、"))"
    }

    func resetToBundled() {
        try? FileManager.default.removeItem(at: Self.cacheURL)
        apply(Self.bundled())
    }

    // MARK: 私有

    private func apply(_ d: EconomyDataset) {
        dataset = d
        var idx: [String: [String: [Observation]]] = [:]
        for (country, inds) in d.series {
            var m: [String: [Observation]] = [:]
            for (ind, pairs) in inds {
                m[ind] = pairs.compactMap { p in
                    guard p.count >= 2, p[1].isFinite else { return nil }
                    return Observation(year: Int(p[0]), value: p[1])
                }.sorted { $0.year < $1.year }
            }
            idx[country] = m
        }
        index = idx
    }

    private func save() {
        guard let data = try? Self.encoder.encode(dataset) else { return }
        try? data.write(to: Self.cacheURL, options: .atomic)
    }

    private static func load(from url: URL) -> EconomyDataset? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(EconomyDataset.self, from: data)
    }

    private static func bundled() -> EconomyDataset {
        guard let url = Bundle.main.url(forResource: "seed", withExtension: "json"),
              let d = load(from: url) else { return .empty }
        return d
    }
}

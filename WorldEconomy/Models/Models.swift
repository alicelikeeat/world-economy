import Foundation

enum IndicatorUnit: String {
    case usd            // 总量美元
    case usdPerCapita   // 人均美元
    case percent        // 百分比
    case lcuPerUSD      // 本币/美元
    case people         // 人口
}

enum IndicatorCategory: String, CaseIterable, Identifiable {
    case output = "产出与增长"
    case prices = "物价"
    case labor = "就业"
    case money = "利率与汇率"
    case trade = "对外经济"
    case fiscal = "财政与人口"
    var id: String { rawValue }
}

struct Indicator: Identifiable, Hashable {
    let id: String          // 世界银行指标代码
    let name: String
    let shortName: String
    let unit: IndicatorUnit
    let category: IndicatorCategory
    /// true = 越高越好，false = 越低越好，nil = 视情况而定
    let higherIsBetter: Bool?
    let symbol: String
    let summary: String

    static func == (l: Indicator, r: Indicator) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Region: String, CaseIterable, Identifiable {
    case global = "全球与区域"
    case northAmerica = "北美"
    case eastAsia = "东亚与太平洋"
    case europe = "欧洲与中亚"
    case southAsia = "南亚"
    case latinAmerica = "拉丁美洲"
    case mideastAfrica = "中东与非洲"
    var id: String { rawValue }
}

struct Country: Identifiable, Hashable {
    let id: String   // ISO3 代码，同时也是世界银行代码
    let name: String
    let flag: String
    let region: Region
    var isAggregate: Bool { region == .global }
    var label: String { "\(flag) \(name)" }

    static func == (l: Country, r: Country) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct Observation: Identifiable, Hashable {
    let year: Int
    let value: Double
    var id: Int { year }
}

struct IndicatorRoute: Hashable {
    let country: Country
    let indicator: Indicator
}

/// 存盘/内置的数据集。series[国家代码][指标代码] = [[年份, 数值], ...]
struct EconomyDataset: Codable {
    var updatedAt: Date?
    var source: String
    var isSample: Bool
    var series: [String: [String: [[Double]]]]

    static let empty = EconomyDataset(updatedAt: nil, source: "无数据", isSample: true, series: [:])
}

enum YearRange: String, CaseIterable, Identifiable {
    case ten = "10年"
    case twenty = "20年"
    case all = "全部"
    var id: String { rawValue }

    func apply(_ s: [Observation]) -> [Observation] {
        guard let last = s.last?.year else { return s }
        switch self {
        case .ten: return s.filter { $0.year > last - 10 }
        case .twenty: return s.filter { $0.year > last - 20 }
        case .all: return s
        }
    }
}

struct CountryValue: Identifiable {
    let country: Country
    let obs: Observation
    var id: String { country.id }
}

import Foundation

enum Fmt {
    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    static func value(_ v: Double, _ unit: IndicatorUnit) -> String {
        switch unit {
        case .usd: return usd(v)
        case .usdPerCapita: return "$" + (grouped.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v))
        case .percent: return String(format: "%.1f%%", v)
        case .lcuPerUSD:
            if abs(v) < 10 { return String(format: "%.3f", v) }
            if abs(v) < 1000 { return String(format: "%.1f", v) }
            return grouped.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v)
        case .people: return people(v)
        }
    }

    static func usd(_ v: Double) -> String {
        let a = abs(v)
        if a >= 1e12 { return String(format: "%.2f 万亿美元", v / 1e12) }
        if a >= 1e8 { return String(format: "%.0f 亿美元", v / 1e8) }
        return String(format: "%.0f 美元", v)
    }

    static func people(_ v: Double) -> String {
        if v >= 1e8 { return String(format: "%.2f 亿人", v / 1e8) }
        if v >= 1e4 { return String(format: "%.0f 万人", v / 1e4) }
        return String(format: "%.0f 人", v)
    }

    /// 坐标轴用的短格式
    static func axis(_ v: Double, _ unit: IndicatorUnit) -> String {
        switch unit {
        case .usd:
            if abs(v) >= 1e12 { return String(format: "%g万亿", (v / 1e12 * 10).rounded() / 10) }
            if abs(v) >= 1e8 { return String(format: "%.0f亿", v / 1e8) }
            return String(format: "%.0f", v)
        case .usdPerCapita:
            if abs(v) >= 1e4 { return String(format: "%g万", (v / 1e4 * 10).rounded() / 10) }
            return String(format: "%.0f", v)
        case .percent: return String(format: "%g%%", (v * 10).rounded() / 10)
        case .lcuPerUSD:
            if abs(v) >= 1e4 { return String(format: "%g万", (v / 1e4 * 10).rounded() / 10) }
            return String(format: "%g", (v * 100).rounded() / 100)
        case .people:
            if v >= 1e8 { return String(format: "%g亿", (v / 1e8 * 10).rounded() / 10) }
            return String(format: "%.0f万", v / 1e4)
        }
    }

    /// 变化量：百分比指标显示“个百分点”，其他显示相对变化
    static func delta(_ new: Double, _ old: Double, _ unit: IndicatorUnit) -> String {
        if unit == .percent {
            return String(format: "%@%.1f 个百分点", new - old >= 0 ? "+" : "−", abs(new - old))
        }
        guard old != 0 else { return "—" }
        let pct = (new - old) / abs(old) * 100
        return String(format: "%@%.1f%%", pct >= 0 ? "+" : "−", abs(pct))
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }

    static func signed(_ v: Double, digits: Int = 1) -> String {
        String(format: "%@%.\(digits)f", v >= 0 ? "+" : "−", abs(v))
    }
}

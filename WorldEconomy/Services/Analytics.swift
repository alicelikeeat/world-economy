import Foundation

enum Analytics {
    static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    static func stdDev(_ xs: [Double]) -> Double? {
        guard xs.count >= 2, let m = mean(xs) else { return nil }
        let v = xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count - 1)
        return v.squareRoot()
    }

    /// 最近 n 年的均值
    static func recentMean(_ s: [Observation], years: Int) -> Double? {
        guard let last = s.last?.year else { return nil }
        return mean(s.filter { $0.year > last - years }.map(\.value))
    }

    /// 年复合增长率（%），用于总量类指标
    static func cagr(_ s: [Observation], years: Int) -> Double? {
        guard let end = s.last, let start = s.last(where: { $0.year <= end.year - years }),
              start.value > 0, end.value > 0 else { return nil }
        let n = Double(end.year - start.year)
        guard n > 0 else { return nil }
        return (pow(end.value / start.value, 1 / n) - 1) * 100
    }

    /// 与 n 年前相比的变化（绝对差）
    static func change(_ s: [Observation], years: Int) -> (delta: Double, from: Int)? {
        guard let end = s.last, let start = s.last(where: { $0.year <= end.year - years }) else { return nil }
        return (end.value - start.value, start.year)
    }

    struct LinearFit {
        let slope: Double
        let intercept: Double
        let r2: Double
        func predict(_ x: Double) -> Double { intercept + slope * x }
    }

    static func linearFit(xs: [Double], ys: [Double]) -> LinearFit? {
        let n = Double(xs.count)
        guard xs.count == ys.count, xs.count >= 3, let mx = mean(xs), let my = mean(ys) else { return nil }
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in xs.indices {
            sxy += (xs[i] - mx) * (ys[i] - my)
            sxx += (xs[i] - mx) * (xs[i] - mx)
            syy += (ys[i] - my) * (ys[i] - my)
        }
        guard sxx > 0, n > 0 else { return nil }
        let slope = sxy / sxx
        let r2 = syy > 0 ? (sxy * sxy) / (sxx * syy) : 1
        return LinearFit(slope: slope, intercept: my - slope * mx, r2: r2)
    }

    static func linearFit(_ s: [Observation]) -> LinearFit? {
        linearFit(xs: s.map { Double($0.year) }, ys: s.map(\.value))
    }

    /// 用最近 window 年做线性趋势外推。总量类指标在对数空间拟合（即按复合增速外推）。
    static func extrapolate(_ s: [Observation], unit: IndicatorUnit, window: Int, ahead: Int) -> [Observation] {
        guard let last = s.last else { return [] }
        let recent = s.filter { $0.year > last.year - window }
        let logScale = (unit == .usd || unit == .usdPerCapita || unit == .people) && recent.allSatisfy { $0.value > 0 }
        let ys = recent.map { logScale ? log($0.value) : $0.value }
        guard let fit = linearFit(xs: recent.map { Double($0.year) }, ys: ys) else { return [] }
        var out = [last]
        for k in 1...max(1, ahead) {
            let x = Double(last.year + k)
            let y = fit.predict(x)
            out.append(Observation(year: last.year + k, value: logScale ? exp(y) : y))
        }
        return out
    }

    struct Pair: Identifiable {
        let year: Int
        let x: Double
        let y: Double
        var id: Int { year }
    }

    static func align(_ a: [Observation], _ b: [Observation]) -> [Pair] {
        let bm = Dictionary(b.map { ($0.year, $0.value) }, uniquingKeysWith: { f, _ in f })
        return a.compactMap { o in bm[o.year].map { Pair(year: o.year, x: o.value, y: $0) } }
    }

    static func correlation(_ pairs: [Pair]) -> Double? {
        guard pairs.count >= 3 else { return nil }
        let xs = pairs.map(\.x), ys = pairs.map(\.y)
        guard let mx = mean(xs), let my = mean(ys) else { return nil }
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for p in pairs {
            sxy += (p.x - mx) * (p.y - my)
            sxx += (p.x - mx) * (p.x - mx)
            syy += (p.y - my) * (p.y - my)
        }
        guard sxx > 0, syy > 0 else { return nil }
        return sxy / (sxx * syy).squareRoot()
    }

    static func describeCorrelation(_ r: Double) -> String {
        let a = abs(r)
        let strength: String
        switch a {
        case 0.7...: strength = "强"
        case 0.4..<0.7: strength = "中等"
        case 0.2..<0.4: strength = "弱"
        default: return "几乎不相关"
        }
        return "\(strength)\(r > 0 ? "正" : "负")相关"
    }

    /// 斜率的文字描述
    static func trendText(_ fit: LinearFit, unit: IndicatorUnit, meanLevel: Double) -> String {
        let rel: Double
        switch unit {
        case .percent:
            rel = fit.slope
            if abs(rel) < 0.05 { return "基本持平" }
            return String(format: "每年%@约 %.2f 个百分点", rel > 0 ? "上升" : "下降", abs(rel))
        default:
            guard meanLevel != 0 else { return "—" }
            rel = fit.slope / abs(meanLevel) * 100
            if abs(rel) < 0.3 { return "基本持平" }
            return String(format: "每年%@约 %.1f%%（线性）", rel > 0 ? "上升" : "下降", abs(rel))
        }
    }

    // MARK: 经济体检

    struct HealthItem: Identifiable {
        let name: String
        let score: Double
        let detail: String
        var id: String { name }
    }

    struct HealthReport {
        let items: [HealthItem]
        var overall: Double? { mean(items.map(\.score)) }
    }

    static func clamp(_ v: Double) -> Double { min(100, max(0, v)) }

    @MainActor
    static func health(_ store: DataStore, _ c: Country) -> HealthReport {
        var items: [HealthItem] = []
        if let g = recentMean(store.series(c, .gdpGrowth), years: 5) {
            items.append(HealthItem(name: "增长", score: clamp(50 + g * 10), detail: String(format: "近 5 年平均增速 %.1f%%", g)))
        }
        if let p = recentMean(store.series(c, .inflation), years: 3) {
            items.append(HealthItem(name: "物价", score: clamp(100 - abs(p - 2) * 12), detail: String(format: "近 3 年平均通胀 %.1f%%，目标约 2%%", p)))
        }
        if let u = store.latest(c, .unemployment)?.value {
            items.append(HealthItem(name: "就业", score: clamp(100 - (u - 3) * 10), detail: String(format: "最新失业率 %.1f%%", u)))
        }
        if let ca = recentMean(store.series(c, .currentAccount), years: 3) {
            items.append(HealthItem(name: "外部平衡", score: clamp(70 + ca * 6), detail: String(format: "近 3 年经常账户 %@%.1f%% GDP", ca >= 0 ? "+" : "", ca)))
        }
        if let d = store.latest(c, .govDebt)?.value {
            items.append(HealthItem(name: "财政", score: clamp(100 - max(0, d - 40) * 0.8), detail: String(format: "中央政府债务 %.0f%% GDP", d)))
        }
        return HealthReport(items: items)
    }

    /// 痛苦指数 = 通胀率 + 失业率（取两者都有数据的最新年份）
    @MainActor
    static func misery(_ store: DataStore, _ c: Country) -> (year: Int, value: Double, inflation: Double, unemployment: Double)? {
        let pairs = align(store.series(c, .inflation), store.series(c, .unemployment))
        guard let p = pairs.last else { return nil }
        return (p.year, p.x + p.y, p.x, p.y)
    }

    @MainActor
    static func miserySeries(_ store: DataStore, _ c: Country) -> [Observation] {
        align(store.series(c, .inflation), store.series(c, .unemployment)).map { Observation(year: $0.year, value: $0.x + $0.y) }
    }
}

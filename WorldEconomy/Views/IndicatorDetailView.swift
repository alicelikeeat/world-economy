import SwiftUI
import Charts

struct IndicatorDetailView: View {
    @EnvironmentObject var store: DataStore
    let country: Country
    let indicator: Indicator

    @State private var range: YearRange = .twenty
    @State private var showTrend = false
    @State private var showForecast = false
    @State private var selectedYear: Int?

    private var full: [Observation] { store.series(country, indicator) }
    private var shown: [Observation] { range.apply(full) }
    private var useBars: Bool { indicator == .gdpGrowth || indicator == .currentAccount || indicator == .realRate }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                chartCard
                if let last = full.last {
                    SchoolTakesCard(country: country, indicator: indicator, value: last.value)
                    statsCard
                    rankCard
                }
                aboutCard
                ConceptLinksCard(indicator: indicator)
                if !full.isEmpty { tableCard }
                DataSourceFootnote()
            }
            .padding()
        }
        .navigationTitle("\(country.flag) \(indicator.shortName)")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }

    // MARK: 图表

    private var forecast: [Observation] {
        showForecast ? Analytics.extrapolate(full, unit: indicator.unit, window: 10, ahead: 3) : []
    }

    private var fit: Analytics.LinearFit? { Analytics.linearFit(shown) }

    private var selected: Observation? {
        guard let y = selectedYear else { return nil }
        return shown.min { abs($0.year - y) < abs($1.year - y) }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(indicator.name).font(.headline)
                if let s = selected {
                    Text("\(String(s.year)) 年：\(Fmt.value(s.value, indicator.unit))").font(.subheadline.monospacedDigit().bold())
                        .glassChip(tint: .cyan)
                } else if let last = full.last {
                    Text("最新 \(String(last.year)) 年：\(Fmt.value(last.value, indicator.unit))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Picker("范围", selection: $range) {
                ForEach(YearRange.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if shown.isEmpty {
                EmptyHint()
            } else {
                Chart {
                    if indicator.unit == .percent {
                        RuleMark(y: .value("零", 0.0)).foregroundStyle(.white.opacity(0.25))
                    }
                    ForEach(shown) { p in
                        if useBars {
                            BarMark(x: .value("年份", p.year), y: .value(indicator.shortName, p.value))
                                .foregroundStyle(p.value >= 0 ? Color.green.gradient : Color.red.gradient)
                        } else {
                            AreaMark(x: .value("年份", p.year), y: .value(indicator.shortName, p.value))
                                .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.35), .cyan.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(.monotone)
                            LineMark(x: .value("年份", p.year), y: .value(indicator.shortName, p.value), series: .value("系列", "数据"))
                                .foregroundStyle(.cyan)
                                .interpolationMethod(.monotone)
                                .lineStyle(StrokeStyle(lineWidth: 2.5))
                        }
                    }
                    if showTrend, let fit, let first = shown.first, let last = shown.last {
                        LineMark(x: .value("年份", first.year), y: .value("趋势", fit.predict(Double(first.year))), series: .value("系列", "趋势"))
                            .foregroundStyle(.yellow)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        LineMark(x: .value("年份", last.year), y: .value("趋势", fit.predict(Double(last.year))), series: .value("系列", "趋势"))
                            .foregroundStyle(.yellow)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                    ForEach(forecast) { p in
                        LineMark(x: .value("年份", p.year), y: .value("外推", p.value), series: .value("系列", "外推"))
                            .foregroundStyle(.orange)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        PointMark(x: .value("年份", p.year), y: .value("外推", p.value))
                            .foregroundStyle(.orange)
                            .symbolSize(18)
                    }
                    if let s = selected {
                        RuleMark(x: .value("年份", s.year))
                            .foregroundStyle(.white.opacity(0.5))
                        PointMark(x: .value("年份", s.year), y: .value(indicator.shortName, s.value))
                            .foregroundStyle(.white)
                            .symbolSize(60)
                    }
                }
                .chartXSelection(value: $selectedYear)
                .yearAxis()
                .valueAxis(indicator.unit)
                .frame(height: 240)

                Toggle("显示线性趋势", isOn: $showTrend).font(.subheadline)
                Toggle("趋势外推 3 年（基于近 10 年）", isOn: $showForecast).font(.subheadline)
                if showForecast, let f = forecast.last {
                    Text("外推到 \(String(f.year)) 年约为 \(Fmt.value(f.value, indicator.unit))。这只是把过去的趋势延长，不是预测。")
                        .font(.caption2).foregroundStyle(.orange)
                }
            }
        }
        .glassCard()
    }

    // MARK: 统计

    private var statsCard: some View {
        let last = full.last!
        let isLevel = indicator.unit == .usd || indicator.unit == .usdPerCapita || indicator.unit == .people
        let m5 = Analytics.recentMean(full, years: 5)
        let m10 = Analytics.recentMean(full, years: 10)
        let sd = Analytics.stdDev(YearRange.ten.apply(full).map(\.value))
        let cagr10 = Analytics.cagr(full, years: 10)
        let ch10 = Analytics.change(full, years: 10)
        return VStack(alignment: .leading, spacing: 12) {
            Text("统计分析").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    StatCell(title: "最新值", value: Fmt.value(last.value, indicator.unit), note: "\(String(last.year)) 年")
                    if full.count >= 2 {
                        StatCell(title: "较上年", value: Fmt.delta(last.value, full[full.count - 2].value, indicator.unit))
                    } else {
                        StatCell(title: "较上年", value: "—")
                    }
                }
                GridRow {
                    StatCell(title: "5 年均值", value: m5.map { Fmt.value($0, indicator.unit) } ?? "—")
                    StatCell(title: "10 年均值", value: m10.map { Fmt.value($0, indicator.unit) } ?? "—")
                }
                GridRow {
                    if isLevel {
                        StatCell(title: "10 年复合增速", value: cagr10.map { Fmt.signed($0) + "%" } ?? "—")
                    } else if let ch10 {
                        StatCell(title: "较 \(String(ch10.from)) 年", value: Fmt.delta(last.value, last.value - ch10.delta, indicator.unit))
                    } else {
                        StatCell(title: "10 年变化", value: "—")
                    }
                    StatCell(title: "10 年波动（标准差）", value: sd.map { isLevel ? Fmt.value($0, indicator.unit) : String(format: "%.2f", $0) } ?? "—")
                }
            }
            if let fit, let m = Analytics.mean(shown.map(\.value)) {
                HStack(alignment: .top) {
                    Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(range.rawValue)趋势：\(Analytics.trendText(fit, unit: indicator.unit, meanLevel: m))").font(.subheadline)
                        Text(String(format: "拟合优度 R² = %.2f（越接近 1，趋势越明显）", fit.r2)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            if let insight = insight {
                HStack(alignment: .top) {
                    Image(systemName: "lightbulb").foregroundStyle(.cyan)
                    Text(insight).font(.subheadline)
                }
            }
        }
        .glassCard()
    }

    private var insight: String? {
        guard let last = full.last, let m10 = Analytics.recentMean(full, years: 10) else { return nil }
        let higher = last.value > m10
        switch indicator.id {
        case Indicator.gdpGrowth.id:
            return higher ? "最新增速高于近 10 年平均水平，经济处在相对较热的阶段。" : "最新增速低于近 10 年平均水平，增长动能偏弱。"
        case Indicator.inflation.id:
            if last.value < 0 { return "物价在下降（通缩），需要留意需求不足。" }
            if last.value <= 3 { return "通胀处在温和区间，接近多数央行约 2% 的目标。" }
            return higher ? "通胀高于近 10 年平均，物价压力偏大。" : "通胀仍偏高，但已低于近 10 年平均。"
        case Indicator.unemployment.id:
            return higher ? "失业率高于近 10 年平均，劳动力市场偏松。" : "失业率低于近 10 年平均，劳动力市场偏紧。"
        case Indicator.exchangeRate.id:
            return higher ? "本币兑美元弱于近 10 年平均水平。" : "本币兑美元强于近 10 年平均水平。"
        case Indicator.govDebt.id:
            return last.value > 90 ? "债务水平较高，财政空间有限。" : nil
        default:
            return nil
        }
    }

    private var rankCard: some View {
        let all = store.latestValues(indicator).sorted { $0.obs.value > $1.obs.value }
        let pos = all.firstIndex { $0.country.id == country.id }
        return Group {
            if let pos, !country.isAggregate {
                HStack {
                    Image(systemName: "list.number").foregroundStyle(.cyan)
                    Text("在本应用收录的 \(all.count) 个经济体中排第 \(pos + 1) 位（从高到低）")
                        .font(.subheadline)
                }
                .glassCard(padding: 12)
            }
        }
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("指标说明", systemImage: "info.circle").font(.headline)
            Text(indicator.summary).font(.subheadline).foregroundStyle(.secondary)
            Text("世界银行代码：\(indicator.id)").font(.caption2.monospaced()).foregroundStyle(.tertiary)
        }
        .glassCard()
    }

    private var tableCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("历年数据").font(.headline)
            ForEach(Array(full.suffix(20).reversed())) { p in
                HStack {
                    Text(String(p.year)).font(.subheadline.monospacedDigit())
                    Spacer()
                    Text(Fmt.value(p.value, indicator.unit)).font(.subheadline.monospacedDigit())
                }
                Divider().opacity(0.3)
            }
        }
        .glassCard()
    }
}

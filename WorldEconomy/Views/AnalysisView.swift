import SwiftUI
import Charts

struct AnalysisView: View {
    enum Tool: String, CaseIterable, Identifiable, Hashable {
        case quadrant, phillips, correlation, forecast, ranking, misery, health
        var id: String { rawValue }
        var title: String {
            switch self {
            case .quadrant: return "全球增长–通胀象限"
            case .phillips: return "菲利普斯曲线"
            case .correlation: return "指标相关性"
            case .forecast: return "趋势外推"
            case .ranking: return "全球排名"
            case .misery: return "痛苦指数排行"
            case .health: return "经济体检排行"
            }
        }
        var subtitle: String {
            switch self {
            case .quadrant: return "各经济体最新增速与通胀的散点图，看谁在“滞胀”、谁在“过热”"
            case .phillips: return "失业率与通胀率之间是否存在此消彼长"
            case .correlation: return "任选两个指标，计算相关系数并画回归线"
            case .forecast: return "按近年趋势把一条曲线向后延长几年"
            case .ranking: return "任选指标，把所有经济体从高到低排开"
            case .misery: return "通胀率 + 失业率，看哪里的日子最难过"
            case .health: return "增长、物价、就业、外部平衡、财政综合打分"
            }
        }
        var symbol: String {
            switch self {
            case .quadrant: return "square.grid.2x2"
            case .phillips: return "point.3.connected.trianglepath.dotted"
            case .correlation: return "chart.dots.scatter"
            case .forecast: return "arrow.up.right.circle"
            case .ranking: return "list.number"
            case .misery: return "thermometer.medium"
            case .health: return "stethoscope"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    GlassGroup {
                VStack(spacing: 12) {
                ForEach(Tool.allCases) { tool in
                        NavigationLink(value: tool) {
                            HStack(spacing: 14) {
                                Image(systemName: tool.symbol)
                                    .font(.title2)
                                    .foregroundStyle(.cyan)
                                    .frame(width: 36)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tool.title).font(.headline)
                                    Text(tool.subtitle).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                            .glassCard(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                }
                    DataSourceFootnote()
                }
                .padding()
            }
            .navigationTitle("分析工具")
            .navigationDestination(for: Tool.self) { tool in
                Group {
                    switch tool {
                    case .quadrant: QuadrantView()
                    case .phillips: PhillipsView()
                    case .correlation: CorrelationView()
                    case .forecast: ForecastView()
                    case .ranking: GlobalRankingView()
                    case .misery: MiseryRankingView()
                    case .health: HealthRankingView()
                    }
                }
                .navigationTitle(tool.title)
                .navigationBarTitleDisplayMode(.inline)
            }
            .economyScreen()
        }
    }
}

/// 分析子页面的通用外壳
struct AnalysisPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                content
                DataSourceFootnote()
            }
            .padding()
        }
        .background(AppBackground())
    }
}

// MARK: - 象限图

struct QuadrantView: View {
    @EnvironmentObject var store: DataStore

    struct Dot: Identifiable { let country: Country; let growth: Double; let inflation: Double; let year: Int; var id: String { country.id } }

    var dots: [Dot] {
        Country.economies.compactMap { c -> Dot? in
            let pairs = Analytics.align(store.series(c, .gdpGrowth), store.series(c, .inflation))
            guard let p = pairs.last else { return nil }
            return Dot(country: c, growth: p.x, inflation: p.y, year: p.year)
        }
    }

    var body: some View {
        let data = dots
        AnalysisPage {
            VStack(alignment: .leading, spacing: 10) {
                Text("横轴：实际 GDP 增速　纵轴：通胀率").font(.caption).foregroundStyle(.secondary)
                if data.isEmpty {
                    EmptyHint()
                } else {
                    Chart {
                        RuleMark(x: .value("增速", 2.0)).foregroundStyle(.white.opacity(0.25)).lineStyle(StrokeStyle(dash: [4, 4]))
                        RuleMark(y: .value("通胀", 3.0)).foregroundStyle(.white.opacity(0.25)).lineStyle(StrokeStyle(dash: [4, 4]))
                        ForEach(data) { d in
                            PointMark(x: .value("增速", d.growth), y: .value("通胀", min(d.inflation, 30)))
                                .symbol { Text(d.country.flag).font(.system(size: 18)) }
                        }
                    }
                    .chartXAxisLabel("增速 %")
                    .chartYAxisLabel("通胀 %（超过 30% 按 30% 显示）")
                    .frame(height: 340)
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                        GridRow {
                            Label("右上：过热（高增长、高通胀）", systemImage: "flame").foregroundStyle(.orange)
                        }
                        GridRow {
                            Label("左上：滞胀（低增长、高通胀）", systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                        }
                        GridRow {
                            Label("右下：理想（高增长、低通胀）", systemImage: "checkmark.seal").foregroundStyle(.green)
                        }
                        GridRow {
                            Label("左下：疲软（低增长、低通胀）", systemImage: "tortoise").foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    Text("分界线：增速 2%、通胀 3%。各经济体取两项都有数据的最新年份。").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 6) {
                Text("分组").font(.headline)
                ForEach(groups) { g in
                    if !g.items.isEmpty {
                        Text(g.title).font(.subheadline.bold()).padding(.top, 4)
                        Text(g.items.map { "\($0.country.flag)\($0.country.name)" }.joined(separator: "　")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .glassCard()
        }
    }

    struct DotGroup: Identifiable { let title: String; let items: [Dot]; var id: String { title } }

    private var groups: [DotGroup] {
        let d = dots
        return [
            DotGroup(title: "过热", items: d.filter { $0.growth >= 2 && $0.inflation > 3 }),
            DotGroup(title: "滞胀", items: d.filter { $0.growth < 2 && $0.inflation > 3 }),
            DotGroup(title: "理想", items: d.filter { $0.growth >= 2 && $0.inflation <= 3 }),
            DotGroup(title: "疲软", items: d.filter { $0.growth < 2 && $0.inflation <= 3 }),
        ]
    }
}

// MARK: - 菲利普斯曲线

struct PhillipsView: View {
    @EnvironmentObject var store: DataStore
    @State private var countryID = "USA"
    @State private var range: YearRange = .twenty

    var body: some View {
        let c = Country.with(id: countryID) ?? .world
        let pairs = Analytics.align(range.apply(store.series(c, .unemployment)), store.series(c, .inflation))
        let r = Analytics.correlation(pairs)
        let fit = Analytics.linearFit(xs: pairs.map(\.x), ys: pairs.map(\.y))
        AnalysisPage {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("国家").font(.subheadline.bold())
                    Spacer()
                    CountryPicker(title: "国家", selection: $countryID)
                }
                Picker("范围", selection: $range) { ForEach(YearRange.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
                if pairs.count < 3 {
                    EmptyHint(text: "这个国家的数据不够画图。")
                } else {
                    ScatterChart(pairs: pairs, fit: fit, xLabel: "失业率 %", yLabel: "通胀率 %", showYears: true)
                    if let r {
                        StatCell(title: "相关系数 r", value: String(format: "%.2f", r), note: Analytics.describeCorrelation(r))
                    }
                    Text(phillipsText(r))
                        .font(.subheadline)
                }
            }
            .glassCard()
        }
    }

    private func phillipsText(_ r: Double?) -> String {
        guard let r else { return "" }
        if r < -0.3 { return "失业率低的年份通胀往往更高，符合传统菲利普斯曲线的“此消彼长”。" }
        if r > 0.3 { return "失业率和通胀同涨同跌，与传统菲利普斯曲线相反，可能受供给冲击（如能源价格）影响。" }
        return "两者关系不明显，近年许多经济体的菲利普斯曲线都变得很平坦。"
    }
}

struct ScatterChart: View {
    let pairs: [Analytics.Pair]
    let fit: Analytics.LinearFit?
    let xLabel: String
    let yLabel: String
    var showYears = false

    var body: some View {
        let xs = pairs.map(\.x)
        let lo = xs.min() ?? 0, hi = xs.max() ?? 1
        Chart {
            ForEach(pairs) { p in
                PointMark(x: .value(xLabel, p.x), y: .value(yLabel, p.y))
                    .foregroundStyle(.cyan)
                    .symbolSize(50)
                    .annotation(position: .top, spacing: 2) {
                        if showYears { Text("’" + String(String(p.year).suffix(2))).font(.system(size: 8)).foregroundStyle(.secondary) }
                    }
            }
            if let fit {
                LineMark(x: .value(xLabel, lo), y: .value(yLabel, fit.predict(lo)), series: .value("系列", "回归"))
                    .foregroundStyle(.yellow)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                LineMark(x: .value(xLabel, hi), y: .value(yLabel, fit.predict(hi)), series: .value("系列", "回归"))
                    .foregroundStyle(.yellow)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .chartXAxisLabel(xLabel)
        .chartYAxisLabel(yLabel)
        .chartXScale(domain: .automatic(includesZero: false))
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 280)
    }
}

// MARK: - 相关性

struct CorrelationView: View {
    @EnvironmentObject var store: DataStore
    @State private var countryID = "CHN"
    @State private var xID = Indicator.exports.id
    @State private var yID = Indicator.gdpGrowth.id

    var body: some View {
        let c = Country.with(id: countryID) ?? .world
        let xi = Indicator.with(id: xID) ?? .exports
        let yi = Indicator.with(id: yID) ?? .gdpGrowth
        let pairs = Analytics.align(store.series(c, xi), store.series(c, yi))
        let r = Analytics.correlation(pairs)
        let fit = Analytics.linearFit(xs: pairs.map(\.x), ys: pairs.map(\.y))
        AnalysisPage {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text("国家").font(.subheadline.bold()); Spacer(); CountryPicker(title: "国家", selection: $countryID) }
                HStack { Text("横轴").font(.subheadline.bold()); Spacer(); IndicatorPicker(title: "横轴", selection: $xID) }
                HStack { Text("纵轴").font(.subheadline.bold()); Spacer(); IndicatorPicker(title: "纵轴", selection: $yID) }
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                if pairs.count < 3 {
                    EmptyHint(text: "两个指标重叠的年份不足 3 年。")
                } else {
                    ScatterChart(pairs: pairs, fit: fit, xLabel: xi.shortName, yLabel: yi.shortName, showYears: pairs.count <= 25)
                    HStack(alignment: .top) {
                        StatCell(title: "相关系数 r", value: r.map { String(format: "%.2f", $0) } ?? "—", note: r.map(Analytics.describeCorrelation))
                        StatCell(title: "样本年数", value: "\(pairs.count)", note: "\(String(pairs.first!.year))–\(String(pairs.last!.year))")
                        StatCell(title: "R²", value: fit.map { String(format: "%.2f", $0.r2) } ?? "—")
                    }
                    Text("相关不等于因果。时间序列常有共同趋势，相关系数会被高估。").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .glassCard()
        }
    }
}

// MARK: - 趋势外推

struct ForecastView: View {
    @EnvironmentObject var store: DataStore
    @State private var countryID = "CHN"
    @State private var indicatorID = Indicator.gdp.id
    @State private var window = 10
    @State private var ahead = 5

    var body: some View {
        let c = Country.with(id: countryID) ?? .world
        let ind = Indicator.with(id: indicatorID) ?? .gdp
        let s = YearRange.twenty.apply(store.series(c, ind))
        let f = Analytics.extrapolate(store.series(c, ind), unit: ind.unit, window: window, ahead: ahead)
        AnalysisPage {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text("国家").font(.subheadline.bold()); Spacer(); CountryPicker(title: "国家", selection: $countryID) }
                HStack { Text("指标").font(.subheadline.bold()); Spacer(); IndicatorPicker(title: "指标", selection: $indicatorID) }
                Stepper("拟合最近 \(window) 年", value: $window, in: 5...25)
                Stepper("向后外推 \(ahead) 年", value: $ahead, in: 1...10)
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 10) {
                if s.count < 3 {
                    EmptyHint()
                } else {
                    Chart {
                        ForEach(s) { p in
                            LineMark(x: .value("年份", p.year), y: .value("值", p.value), series: .value("系列", "实际"))
                                .foregroundStyle(.cyan)
                                .lineStyle(StrokeStyle(lineWidth: 2.5))
                        }
                        ForEach(f) { p in
                            LineMark(x: .value("年份", p.year), y: .value("值", p.value), series: .value("系列", "外推"))
                                .foregroundStyle(.orange)
                                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        }
                    }
                    .yearAxis()
                    .valueAxis(ind.unit)
                    .frame(height: 260)
                    if let last = s.last, let end = f.last, f.count > 1 {
                        Text("按近 \(window) 年的趋势，\(c.name)的\(ind.shortName)将从 \(String(last.year)) 年的 \(Fmt.value(last.value, ind.unit)) 变为 \(String(end.year)) 年的约 \(Fmt.value(end.value, ind.unit))。")
                            .font(.subheadline)
                    }
                    Text(ind.unit == .percent ? "百分比指标按线性趋势外推。" : "总量指标按复合增速（对数线性）外推。")
                        .font(.caption2).foregroundStyle(.secondary)
                    Text("这只是把过去的趋势延长，不考虑周期、政策和冲击，不能当作预测。").font(.caption2).foregroundStyle(.orange)
                }
            }
            .glassCard()
        }
    }
}

// MARK: - 排名

struct GlobalRankingView: View {
    @EnvironmentObject var store: DataStore
    @State private var indicatorID = Indicator.gdpPerCapita.id
    @State private var ascending = false

    var body: some View {
        let ind = Indicator.with(id: indicatorID) ?? .gdpPerCapita
        let rows = store.latestValues(ind).sorted { ascending ? $0.obs.value < $1.obs.value : $0.obs.value > $1.obs.value }
        AnalysisPage {
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text("指标").font(.subheadline.bold()); Spacer(); IndicatorPicker(title: "指标", selection: $indicatorID) }
                Picker("顺序", selection: $ascending) {
                    Text("从高到低").tag(false)
                    Text("从低到高").tag(true)
                }
                .pickerStyle(.segmented)
            }
            .glassCard()

            VStack(alignment: .leading, spacing: 8) {
                if rows.isEmpty {
                    EmptyHint()
                } else {
                    Chart(rows) { r in
                        BarMark(x: .value(ind.shortName, r.obs.value), y: .value("国家", r.country.label))
                            .foregroundStyle(Palette.tone(ind, r.obs.value) == .primary ? Color.cyan.gradient : Palette.tone(ind, r.obs.value).gradient)
                            .cornerRadius(3)
                            .annotation(position: .trailing) {
                                Text(Fmt.value(r.obs.value, ind.unit)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            }
                    }
                    .chartXAxis(.hidden)
                    .chartYScale(domain: rows.map(\.country.label))
                    .chartXScale(range: .plotDimension(endPadding: 90))
                    .frame(height: CGFloat(rows.count) * 26)
                    Text("每个经济体取自己的最新年份，年份可能不同。").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .glassCard()
        }
    }
}

struct MiseryRankingView: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        let rows: [(Country, Double, Int)] = Country.economies.compactMap { c in
            Analytics.misery(store, c).map { (c, $0.value, $0.year) }
        }.sorted { $0.1 > $1.1 }
        AnalysisPage {
            VStack(alignment: .leading, spacing: 8) {
                if rows.isEmpty {
                    EmptyHint()
                } else {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        NavigationLink(value: row.0) {
                            HStack {
                                Text("\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                                Text(row.0.label)
                                Spacer()
                                Text(String(format: "%.1f", row.1)).font(.body.monospacedDigit().bold())
                                    .foregroundStyle(row.1 > 12 ? .red : (row.1 > 8 ? .orange : .green))
                                Text("’" + String(String(row.2).suffix(2))).font(.caption2).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().opacity(0.3)
                    }
                }
            }
            .glassCard()
        }
    }
}

struct HealthRankingView: View {
    @EnvironmentObject var store: DataStore

    var body: some View {
        let rows: [(Country, Double, Int)] = Country.economies.compactMap { c -> (Country, Double, Int)? in
            let r = Analytics.health(store, c)
            guard let o = r.overall, r.items.count >= 3 else { return nil }
            return (c, o, r.items.count)
        }.sorted { $0.1 > $1.1 }
        AnalysisPage {
            VStack(alignment: .leading, spacing: 8) {
                if rows.isEmpty {
                    EmptyHint()
                } else {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        NavigationLink(value: row.0) {
                            HStack {
                                Text("\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                                Text(row.0.label)
                                Spacer()
                                ProgressView(value: row.1, total: 100).tint(Palette.score(row.1)).frame(width: 80)
                                Text(String(format: "%.0f", row.1)).font(.body.monospacedDigit().bold()).frame(width: 34, alignment: .trailing)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().opacity(0.3)
                    }
                    Text("至少有 3 个维度数据的经济体才参与排名。点开可看分项。").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .glassCard()
        }
    }
}

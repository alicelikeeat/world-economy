import SwiftUI
import Charts

struct CentralBankGame: View {
    @EnvironmentObject var store: DataStore

    @State private var inflation = 8.0
    @State private var gap = 1.0
    @State private var neutral = 0.5
    @State private var target = 2.0
    @State private var myRate = 3.0
    @State private var submitted = false
    @State private var scenarioName = "2022 年的美国"
    @State private var realCountryID = "USA"

    struct Scenario: Identifiable {
        let name: String; let emoji: String; let inflation: Double; let gap: Double; let note: String
        var id: String { name }
    }

    private let scenarios: [Scenario] = [
        Scenario(name: "2022 年的美国", emoji: "🇺🇸", inflation: 8.0, gap: 1.0, note: "疫情后需求反弹叠加能源冲击，CPI 一度超过 9%。美联储从接近 0 的利率开始快速加息。"),
        Scenario(name: "1980 年的沃尔克时刻", emoji: "📼", inflation: 13.5, gap: -1.0, note: "两次石油危机后通胀失控，美联储主席沃尔克把利率提高到接近 20%，代价是一场衰退。"),
        Scenario(name: "2009 年金融危机", emoji: "🏚️", inflation: -0.3, gap: -5.0, note: "雷曼倒闭后经济急剧萎缩，各国把利率降到接近 0，并开始量化宽松。"),
        Scenario(name: "日本的通缩年代", emoji: "🇯🇵", inflation: -0.2, gap: -1.5, note: "1990 年代泡沫破裂后，日本长期在零通胀附近徘徊，利率一直贴着零。"),
        Scenario(name: "平静的好年景", emoji: "☀️", inflation: 2.0, gap: 0.0, note: "通胀正好在目标附近，经济运行在潜在水平。"),
    ]

    /// 泰勒规则：i = r* + π + 0.5(π − π*) + 0.5 × 缺口
    private var taylor: Double { neutral + inflation + 0.5 * (inflation - target) + 0.5 * gap }
    private var neutralNominal: Double { neutral + target }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                intro
                scenarioPicker
                dashboard
                decision
                if submitted { result.transition(.move(edge: .bottom).combined(with: .opacity)) }
                realData
            }
            .padding()
        }
        .navigationTitle("你来当央行行长")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .sensoryFeedback(.impact(weight: .medium), trigger: submitted)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("🏦 你现在是央行行长").font(.title3.bold())
            Text("看看经济的“体温”（通胀）和“体力”（产出缺口，正数表示过热，负数表示疲软），然后决定政策利率。最后和经济学家泰勒在 1993 年提出的公式对比一下。")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .glassCard(tint: .cyan)
    }

    private var scenarioPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("选一个历史场景").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                GlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(scenarios) { s in
                            Button {
                                withAnimation(.snappy) {
                                    inflation = s.inflation; gap = s.gap; scenarioName = s.name; submitted = false
                                }
                            } label: {
                                Text("\(s.emoji) \(s.name)").font(.caption.bold())
                                    .glassChip(tint: scenarioName == s.name ? .cyan : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            if let s = scenarios.first(where: { $0.name == scenarioName }) {
                Text(s.note).font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("经济仪表盘").font(.headline)
            SliderRow(title: "通胀率", value: $inflation, range: -2...20, unit: "%", color: inflation > 4 ? .red : (inflation < 1 ? .blue : .green))
            SliderRow(title: "产出缺口", value: $gap, range: -8...6, unit: "%", color: gap > 1 ? .orange : (gap < -1 ? .blue : .green))
            DisclosureGroup("高级设置") {
                SliderRow(title: "通胀目标", value: $target, range: 0...4, unit: "%", color: .secondary)
                SliderRow(title: "中性实际利率 r*", value: $neutral, range: -1...3, unit: "%", color: .secondary)
            }
            .font(.subheadline)
        }
        .glassCard()
        .onChange(of: inflation) { _, _ in submitted = false }
        .onChange(of: gap) { _, _ in submitted = false }
    }

    private var decision: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("你的决定：政策利率").font(.headline)
                Spacer()
                Text(String(format: "%.2f%%", myRate)).font(.title2.bold().monospacedDigit()).foregroundStyle(.cyan)
                    .contentTransition(.numericText(value: myRate))
            }
            Slider(value: $myRate, in: 0...22, step: 0.25)
                .onChange(of: myRate) { _, _ in submitted = false }
            Button {
                withAnimation(.spring(duration: 0.4)) { submitted = true }
            } label: {
                Label("宣布利率决议", systemImage: "megaphone").frame(maxWidth: .infinity)
            }
            .glassButton(prominent: true)
            .controlSize(.large)
        }
        .glassCard()
    }

    private var verdict: (title: String, text: String, color: Color) {
        let floor = max(taylor, 0)
        let diff = myRate - floor
        if taylor < 0 && myRate <= 0.5 {
            return ("理智的选择", "泰勒规则建议的利率是负数，但名义利率很难降到 0 以下太多，这就是“零利率下限”。现实中央行会转向量化宽松和前瞻指引，凯恩斯派还会呼吁财政刺激。", .green)
        }
        if abs(diff) <= 1 { return ("专业水准！", "你的决定和泰勒规则非常接近，市场对你很放心。", .green) }
        if diff < -3 { return ("太鸽了 🕊️", "利率远低于规则建议。经济会被继续“加热”，通胀可能越来越高，货币主义者已经在拍桌子了。", .red) }
        if diff < 0 { return ("略偏鸽派", "比规则建议低一些。如果你判断通胀是暂时的供给冲击，这样做也说得通，但要小心误判。", .orange) }
        if diff > 3 { return ("太鹰了 🦅", "利率远高于规则建议，可能把经济推向衰退、失业率飙升，凯恩斯派会指责你“为了打蚊子而烧房子”。", .red) }
        return ("略偏鹰派", "比规则建议高一些，可以更快压住通胀，但经济增长和就业会付出代价。", .orange)
    }

    /// 玩具模型：利率高于中性水平越多，下一年通胀和缺口下降越多
    private var nextYear: (inflation: Double, gap: Double) {
        let stance = myRate - (neutral + inflation)   // 实际利率减中性实际利率
        let nextGap = gap * 0.6 - 0.5 * stance
        let nextInf = inflation + 0.3 * gap - 0.25 * stance - 0.2 * (inflation - target)
        return (nextInf, nextGap)
    }

    private var result: some View {
        let v = verdict
        let n = nextYear
        return VStack(alignment: .leading, spacing: 12) {
            Text(v.title).font(.title3.bold()).foregroundStyle(v.color)
            Text(v.text).font(.subheadline)
            Chart {
                BarMark(x: .value("利率", myRate), y: .value("谁", "你的决定")).foregroundStyle(Color.cyan.gradient)
                BarMark(x: .value("利率", max(taylor, 0)), y: .value("谁", "泰勒规则")).foregroundStyle(Color.yellow.gradient)
                BarMark(x: .value("利率", neutralNominal), y: .value("谁", "中性利率")).foregroundStyle(Color.gray.gradient)
            }
            .chartXAxisLabel("政策利率 %")
            .frame(height: 120)
            Text(String(format: "泰勒规则 = %.1f + %.1f + 0.5×(%.1f − %.1f) + 0.5×(%.1f) = %.2f%%", neutral, inflation, inflation, target, gap, taylor))
                .font(.caption.monospaced()).foregroundStyle(.secondary)
            Divider().opacity(0.3)
            Text("一年后（玩具模型推演）").font(.subheadline.bold())
            HStack {
                StatCell(title: "通胀", value: String(format: "%.1f%%", n.inflation), note: arrow(n.inflation - inflation),
                         color: abs(n.inflation - target) < abs(inflation - target) ? .green : .orange)
                StatCell(title: "产出缺口", value: String(format: "%+.1f%%", n.gap), note: arrow(n.gap - gap),
                         color: abs(n.gap) < abs(gap) ? .green : .orange)
            }
            Text("这只是帮助理解方向的简化模型，现实中政策效果有 1–2 年的时滞，还受财政、汇率和预期影响。").font(.caption2).foregroundStyle(.tertiary)
            Divider().opacity(0.3)
            Text("其他学派会说").font(.subheadline.bold())
            ForEach(["monetarist", "mmt", "austrian", "behavioral"], id: \.self) { id in
                if let s = School.with(id: id) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(s.emoji)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).font(.caption.bold()).foregroundStyle(.cyan)
                            Text(comment(id)).font(.caption)
                        }
                    }
                }
            }
        }
        .glassCard(tint: v.color)
    }

    private func arrow(_ d: Double) -> String { abs(d) < 0.1 ? "基本不变" : (d > 0 ? "↑ 上升 \(String(format: "%.1f", d))" : "↓ 下降 \(String(format: "%.1f", -d))") }

    private func comment(_ id: String) -> String {
        switch id {
        case "monetarist": return "与其每次拍脑袋，不如让货币供应按固定规则增长，这样大家的预期最稳。"
        case "mmt": return "利率不是控制通胀的最好工具，调整财政支出和税收更直接。"
        case "austrian": return "利率应该由市场决定，央行定价本身就会扭曲投资。"
        case "behavioral": return "怎么说和怎么做同样重要，央行的沟通会直接改变人们的预期。"
        default: return ""
        }
    }

    private var realData: some View {
        let c = Country.with(id: realCountryID) ?? .world
        let inf = store.latest(c, .inflation)
        let g = store.series(c, .gdpGrowth)
        let gapProxy: Double? = {
            guard let last = g.last, let avg = Analytics.recentMean(Array(g.dropLast()), years: 10) else { return nil }
            return max(-8, min(6, last.value - avg))
        }()
        let lend = store.latest(c, .lendingRate)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("用真实数据试试").font(.headline)
                Spacer()
                CountryPicker(title: "国家", selection: $realCountryID, includeAggregates: false)
            }
            if let inf, let gapProxy {
                Text("\(c.name) \(String(inf.year)) 年通胀 \(Fmt.value(inf.value, .percent))，增速比过去 10 年平均\(gapProxy >= 0 ? "高" : "低") \(String(format: "%.1f", abs(gapProxy))) 个百分点（粗略当作产出缺口）。")
                    .font(.subheadline)
                if let lend {
                    Text("当年实际的银行贷款利率约为 \(Fmt.value(lend.value, .percent))（\(String(lend.year)) 年，贷款利率通常高于政策利率）。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button {
                    withAnimation(.snappy) {
                        inflation = max(-2, min(20, inf.value)); gap = gapProxy; scenarioName = c.name; submitted = false
                    }
                } label: {
                    Label("载入 \(c.name) 的数据", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .glassButton()
            } else {
                EmptyHint(text: "这个国家的数据不全，换一个试试。")
            }
        }
        .glassCard()
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(String(format: "%+.1f%@", value, unit)).font(.subheadline.bold().monospacedDigit()).foregroundStyle(color)
            }
            Slider(value: $value, in: range, step: 0.1).tint(color)
        }
    }
}

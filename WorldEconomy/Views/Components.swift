import SwiftUI
import Charts

// MARK: - 液态玻璃风格（iOS 26 原生 Liquid Glass，旧系统回退为磨砂材质）

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 16
    var tint: Color? = nil
    var interactive = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(glass, in: shape)
        } else {
            fallback(content, shape)
        }
        #else
        fallback(content, shape)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint.opacity(0.18)) }
        if interactive { g = g.interactive() }
        return g
    }
    #endif

    private func fallback(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }
}

/// 把一组玻璃元素放进同一个容器，靠近时会像液体一样融合
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    /// 胶囊形玻璃标签
    @ViewBuilder
    func glassChip(tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.padding(.horizontal, 12).padding(.vertical, 7)
                .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.35)).interactive() } ?? Glass.regular.interactive(), in: Capsule())
        } else {
            self.padding(.horizontal, 12).padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
        }
        #else
        self.padding(.horizontal, 12).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
        #endif
    }

    /// 玻璃按钮
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
        #else
        if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        #endif
    }

    /// 标签栏在向下滚动时收起（iOS 26）
    @ViewBuilder
    func minimizingTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22, padding: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding, tint: tint, interactive: interactive))
    }

    /// 统一的背景 + 目的地注册
    func economyScreen() -> some View {
        self
            .background(AppBackground())
            .navigationDestination(for: Country.self) { CountryDetailView(country: $0) }
            .navigationDestination(for: IndicatorRoute.self) { IndicatorDetailView(country: $0.country, indicator: $0.indicator) }
            .navigationDestination(for: School.self) { SchoolDetailView(school: $0) }
            .navigationDestination(for: Concept.self) { ConceptDetailView(concept: $0) }
            .navigationDestination(for: LearnRoute.self) { route in
                switch route {
                case .quiz: QuizView()
                case .centralBank: CentralBankGame()
                case .timeline: SchoolTimelineView()
                }
            }
    }

    /// 年份坐标轴，避免显示成 "2,015"
    func yearAxis(count: Int = 5) -> some View {
        chartXAxis {
            AxisMarks(values: .automatic(desiredCount: count)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let y = value.as(Int.self) { Text(verbatim: String(y)) }
                    else if let d = value.as(Double.self) { Text(verbatim: String(Int(d))) }
                }
            }
        }
        // 年份轴不能从 0 开始，否则数据会挤在最右边
        .chartXScale(domain: .automatic(includesZero: false))
    }

    func valueAxis(_ unit: IndicatorUnit) -> some View {
        chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(Fmt.axis(v, unit)) }
                }
            }
        }
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.07, blue: 0.18), Color(red: 0.05, green: 0.14, blue: 0.28), Color(red: 0.08, green: 0.08, blue: 0.22)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Color.cyan.opacity(0.22)).frame(width: 360).blur(radius: 110).offset(x: -140, y: -260)
            Circle().fill(Color.purple.opacity(0.20)).frame(width: 320).blur(radius: 120).offset(x: 160, y: 220)
            Circle().fill(Color.teal.opacity(0.14)).frame(width: 260).blur(radius: 100).offset(x: 120, y: -40)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 小组件

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.bold())
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}

struct Sparkline: View {
    let data: [Observation]
    var color: Color = .cyan
    var showZero = false

    var body: some View {
        Chart {
            if showZero { RuleMark(y: .value("零", 0.0)).foregroundStyle(.white.opacity(0.2)) }
            ForEach(data) { p in
                LineMark(x: .value("年", p.year), y: .value("值", p.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
        }
        .chartXScale(domain: .automatic(includesZero: false))
        .chartYScale(domain: .automatic(includesZero: showZero))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }
}

struct StatCell: View {
    let title: String
    let value: String
    var note: String? = nil
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            if let note { Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EmptyHint: View {
    var text = "暂无数据，到“数据”页联网刷新后再看。"
    var body: some View {
        Label(text, systemImage: "icloud.slash")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 80)
    }
}

struct CountryPicker: View {
    let title: String
    @Binding var selection: String
    var includeAggregates = true

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(includeAggregates ? Country.all : Country.economies) { c in
                Text(c.label).tag(c.id)
            }
        }
        .pickerStyle(.menu)
    }
}

struct IndicatorPicker: View {
    let title: String
    @Binding var selection: String
    var options: [Indicator] = Indicator.all

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(IndicatorCategory.allCases) { cat in
                let items = options.filter { $0.category == cat }
                if !items.isEmpty {
                    Section(cat.rawValue) {
                        ForEach(items) { i in Label(i.name, systemImage: i.symbol).tag(i.id) }
                    }
                }
            }
        }
        .pickerStyle(.menu)
    }
}

struct DataSourceFootnote: View {
    @EnvironmentObject var store: DataStore
    var body: some View {
        VStack(spacing: 4) {
            Text(store.dataset.isSample ? "当前为内置示例数据（近似值），联网后会自动更新。" : "数据来源：世界银行开放数据 · 更新于 \(Fmt.date(store.dataset.updatedAt))")
            Text("仅供学习研究，不构成投资建议。")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

enum Palette {
    static let series: [Color] = [.cyan, .orange, .green, .pink, .purple, .yellow, .mint, .red, .blue, .brown]

    static func growthColor(_ v: Double) -> Color {
        v >= 0 ? .green : .red
    }

    /// 根据指标好坏方向给数值上色
    static func tone(_ indicator: Indicator, _ v: Double) -> Color {
        switch indicator.id {
        case Indicator.gdpGrowth.id: return v >= 3 ? .green : (v >= 0 ? .primary : .red)
        case Indicator.inflation.id: return v > 6 || v < 0 ? .red : (v > 3 ? .orange : .green)
        case Indicator.unemployment.id: return v > 8 ? .red : (v > 5 ? .orange : .green)
        case Indicator.currentAccount.id: return v < -4 ? .red : (v < 0 ? .orange : .green)
        case Indicator.govDebt.id: return v > 100 ? .red : (v > 60 ? .orange : .green)
        default: return .primary
        }
    }

    static func score(_ s: Double) -> Color {
        s >= 70 ? .green : (s >= 45 ? .yellow : .red)
    }
}

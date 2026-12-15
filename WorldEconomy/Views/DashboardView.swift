import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject var store: DataStore
    @State private var showSettings = false
    @State private var factOffset = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if store.isRefreshing {
                        ProgressView(value: store.progress) { Text("正在从世界银行更新数据…").font(.caption) }
                            .glassCard(padding: 12)
                    }
                    WorldHeaderCard()
                    FunFactCard(offset: $factOffset)
                    SectionHeader(title: "主要经济体", subtitle: "实际 GDP 增速，点开看详情")
                    GlassGroup {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(Country.majors) { c in
                                NavigationLink(value: c) { EconomyTile(country: c) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    GDPShareCard()
                    SectionHeader(title: "全球排行", subtitle: "各经济体最新一年数据")
                    RankingCard(indicator: .gdpGrowth, title: "增长最快")
                    RankingCard(indicator: .inflation, title: "通胀最高")
                    RankingCard(indicator: .unemployment, title: "失业率最高")
                    DataSourceFootnote()
                }
                .padding()
            }
            .navigationTitle("世界经济")
            .refreshable { await store.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await store.refresh() } } label: {
                        Image(systemName: store.isRefreshing ? "hourglass" : "arrow.clockwise")
                    }
                    .disabled(store.isRefreshing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .sheet(isPresented: $showSettings) {
                DataSettingsView()
                    .environmentObject(store)
                    .presentationDetents([.large])
            }
            .economyScreen()
        }
    }
}

struct WorldHeaderCard: View {
    @EnvironmentObject var store: DataStore
    private let world = Country.world

    var body: some View {
        NavigationLink(value: world) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("🌍 全球经济").font(.headline)
                    Spacer()
                    if let y = store.latest(world, .gdpGrowth)?.year {
                        Text("\(String(y)) 年").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .top) {
                    StatCell(title: "世界 GDP", value: store.latest(world, .gdp).map { Fmt.usd($0.value) } ?? "—")
                    StatCell(title: "实际增速", value: store.latest(world, .gdpGrowth).map { Fmt.value($0.value, .percent) } ?? "—",
                             color: store.latest(world, .gdpGrowth).map { Palette.growthColor($0.value) } ?? .primary)
                }
                HStack(alignment: .top) {
                    StatCell(title: "通胀率", value: store.latest(world, .inflation).map { Fmt.value($0.value, .percent) } ?? "—")
                    StatCell(title: "失业率", value: store.latest(world, .unemployment).map { Fmt.value($0.value, .percent) } ?? "—")
                }
                let growth = YearRange.twenty.apply(store.series(world, .gdpGrowth))
                if growth.count > 2 {
                    Sparkline(data: growth, color: .green, showZero: true).frame(height: 54)
                    Text("近 20 年世界经济增速").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassCard(tint: .cyan, interactive: true)
    }
}

struct EconomyTile: View {
    @EnvironmentObject var store: DataStore
    let country: Country

    var body: some View {
        let growth = store.latest(country, .gdpGrowth)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(country.flag).font(.title2)
                Text(country.name).font(.subheadline.bold()).lineLimit(1)
                Spacer(minLength: 0)
            }
            Text(store.latest(country, .gdp).map { Fmt.usd($0.value) } ?? "—")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(growth.map { Fmt.signed($0.value) + "%" } ?? "—")
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(growth.map { Palette.growthColor($0.value) } ?? .primary)
                if let y = growth?.year { Text(String(y)).font(.caption2).foregroundStyle(.secondary) }
            }
            Sparkline(data: YearRange.ten.apply(store.series(country, .gdpGrowth)),
                      color: growth.map { Palette.growthColor($0.value) } ?? .cyan, showZero: true)
                .frame(height: 34)
        }
        .glassCard(cornerRadius: 18, padding: 12, tint: growth.map { Palette.growthColor($0.value) }, interactive: true)
    }
}

struct GDPShareCard: View {
    @EnvironmentObject var store: DataStore

    struct Slice: Identifiable { let name: String; let value: Double; var id: String { name } }

    var slices: [Slice] {
        guard let world = store.latest(.world, .gdp) else { return [] }
        let top = store.latestValues(.gdp)
            .filter { $0.obs.year >= world.year - 1 }
            .sorted { $0.obs.value > $1.obs.value }
            .prefix(7)
        var out = top.map { Slice(name: $0.country.name, value: $0.obs.value) }
        let rest = world.value - out.reduce(0) { $0 + $1.value }
        if rest > 0 { out.append(Slice(name: "其他", value: rest)) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("全球 GDP 构成").font(.headline)
            let data = slices
            if data.isEmpty {
                EmptyHint()
            } else {
                let total = data.reduce(0) { $0 + $1.value }
                HStack(spacing: 16) {
                    Chart(data) { s in
                        SectorMark(angle: .value("GDP", s.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .cornerRadius(3)
                            .foregroundStyle(by: .value("经济体", s.name))
                    }
                    .chartLegend(.hidden)
                    .chartForegroundStyleScale(domain: data.map(\.name), range: Array(Palette.series.prefix(data.count)))
                    .frame(width: 130, height: 130)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(data.enumerated()), id: \.element.id) { i, s in
                            HStack(spacing: 6) {
                                Circle().fill(Palette.series[i % Palette.series.count]).frame(width: 8, height: 8)
                                Text(s.name).font(.caption)
                                Spacer()
                                Text(String(format: "%.1f%%", s.value / total * 100)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .glassCard()
    }
}

struct RankingCard: View {
    @EnvironmentObject var store: DataStore
    let indicator: Indicator
    let title: String
    var count = 6
    var descending = true

    var body: some View {
        let rows = store.latestValues(indicator)
            .sorted { descending ? $0.obs.value > $1.obs.value : $0.obs.value < $1.obs.value }
            .prefix(count)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: indicator.symbol).font(.headline)
                Spacer()
                Text(indicator.name).font(.caption).foregroundStyle(.secondary)
            }
            if rows.isEmpty {
                EmptyHint()
            } else {
                Chart(Array(rows)) { r in
                    BarMark(x: .value(indicator.shortName, r.obs.value), y: .value("国家", r.country.label))
                        .foregroundStyle(Palette.tone(indicator, r.obs.value).gradient)
                        .cornerRadius(4)
                        .annotation(position: .trailing) {
                            Text(Fmt.value(r.obs.value, indicator.unit) + " ’" + String(String(r.obs.year).suffix(2)))
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                }
                .chartXAxis(.hidden)
                .chartXScale(range: .plotDimension(endPadding: 70))
                .frame(height: CGFloat(rows.count) * 30)
            }
        }
        .glassCard()
    }
}

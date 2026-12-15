import SwiftUI
import Charts

struct CountryListView: View {
    @EnvironmentObject var store: DataStore
    @State private var query = ""

    private func matches(_ c: Country) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return c.name.localizedCaseInsensitiveContains(q) || c.id.localizedCaseInsensitiveContains(q)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Region.allCases) { region in
                    let items = Country.all.filter { $0.region == region && matches($0) }
                    if !items.isEmpty {
                        Section(region.rawValue) {
                            ForEach(items) { c in
                                NavigationLink(value: c) { CountryRow(country: c) }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索国家、地区或代码")
            .navigationTitle("国家与地区")
            .economyScreen()
        }
    }
}

struct CountryRow: View {
    @EnvironmentObject var store: DataStore
    let country: Country

    var body: some View {
        HStack(spacing: 12) {
            Text(country.flag).font(.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(country.name).font(.body.weight(.semibold))
                Text(store.latest(country, .gdp).map { "GDP " + Fmt.usd($0.value) } ?? country.id)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let g = store.latest(country, .gdpGrowth) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.signed(g.value) + "%").font(.subheadline.bold().monospacedDigit()).foregroundStyle(Palette.growthColor(g.value))
                    Text("\(String(g.year)) 增速").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 国家详情

struct CountryDetailView: View {
    @EnvironmentObject var store: DataStore
    let country: Country

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                HealthCard(country: country)
                MiseryCard(country: country)
                ForEach(IndicatorCategory.allCases) { cat in
                    let inds = Indicator.all.filter { $0.category == cat }
                    SectionHeader(title: cat.rawValue)
                    GlassGroup {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(inds) { ind in
                                NavigationLink(value: IndicatorRoute(country: country, indicator: ind)) {
                                    IndicatorTile(country: country, indicator: ind)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                DataSourceFootnote()
            }
            .padding()
        }
        .navigationTitle(country.name)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(country.flag).font(.system(size: 48))
                VStack(alignment: .leading) {
                    Text(country.name).font(.title.bold())
                    Text("\(country.region.rawValue) · \(country.id)").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .top) {
                StatCell(title: "GDP", value: store.latest(country, .gdp).map { Fmt.usd($0.value) } ?? "—",
                         note: store.latest(country, .gdp).map { "\(String($0.year)) 年" })
                StatCell(title: "人均 GDP", value: store.latest(country, .gdpPerCapita).map { Fmt.value($0.value, .usdPerCapita) } ?? "—")
                StatCell(title: "人口", value: store.latest(country, .population).map { Fmt.people($0.value) } ?? "—")
            }
            if let share = worldShare {
                Text(String(format: "约占世界经济总量的 %.1f%%", share)).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private var worldShare: Double? {
        guard !country.isAggregate, let g = store.latest(country, .gdp),
              let w = store.value(.world, .gdp, year: g.year), w > 0 else { return nil }
        return g.value / w * 100
    }
}

struct IndicatorTile: View {
    @EnvironmentObject var store: DataStore
    let country: Country
    let indicator: Indicator

    var body: some View {
        let s = store.series(country, indicator)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: indicator.symbol).foregroundStyle(.cyan)
                Text(indicator.shortName).font(.caption.bold()).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
            if let last = s.last {
                Text(Fmt.value(last.value, indicator.unit))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Palette.tone(indicator, last.value))
                    .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 4) {
                    Text(String(last.year))
                    if s.count >= 2 {
                        Text(Fmt.delta(last.value, s[s.count - 2].value, indicator.unit))
                    }
                }
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Sparkline(data: YearRange.ten.apply(s), color: .cyan, showZero: indicator.unit == .percent)
                    .frame(height: 28)
            } else {
                Text("暂无数据").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 34)
            }
        }
        .glassCard(cornerRadius: 18, padding: 12, interactive: true)
    }
}

struct HealthCard: View {
    @EnvironmentObject var store: DataStore
    let country: Country

    var body: some View {
        let report = Analytics.health(store, country)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("经济体检", systemImage: "stethoscope").font(.headline)
                Spacer()
                if let o = report.overall {
                    Gauge(value: o, in: 0...100) { Text("综合") } currentValueLabel: { Text(String(format: "%.0f", o)) }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(Palette.score(o))
                        .scaleEffect(0.8)
                }
            }
            if report.items.isEmpty {
                EmptyHint()
            } else {
                ForEach(report.items) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(item.name).font(.subheadline.bold())
                            Spacer()
                            Text(String(format: "%.0f 分", item.score)).font(.caption.monospacedDigit()).foregroundStyle(Palette.score(item.score))
                        }
                        ProgressView(value: item.score, total: 100).tint(Palette.score(item.score))
                        Text(item.detail).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Text("按增长、物价、就业、外部平衡、财政五个维度简单打分（0–100），只用于横向比较，不是评级。")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .glassCard()
    }
}

struct MiseryCard: View {
    @EnvironmentObject var store: DataStore
    let country: Country

    var body: some View {
        if let m = Analytics.misery(store, country) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("痛苦指数", systemImage: "thermometer.medium").font(.headline)
                    Spacer()
                    Text(String(m.year)).font(.caption).foregroundStyle(.secondary)
                }
                HStack(alignment: .top) {
                    StatCell(title: "指数", value: String(format: "%.1f", m.value), color: m.value > 12 ? .red : (m.value > 8 ? .orange : .green))
                    StatCell(title: "通胀", value: Fmt.value(m.inflation, .percent))
                    StatCell(title: "失业", value: Fmt.value(m.unemployment, .percent))
                }
                Sparkline(data: YearRange.twenty.apply(Analytics.miserySeries(store, country)), color: .orange).frame(height: 36)
                Text("通胀率与失业率之和，数值越高，普通人的经济压力越大。").font(.caption2).foregroundStyle(.tertiary)
            }
            .glassCard()
        }
    }
}

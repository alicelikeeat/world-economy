import SwiftUI
import Charts

struct CompareView: View {
    @EnvironmentObject var store: DataStore
    @AppStorage("compare.countries") private var countriesRaw = "USA,CHN,JPN,DEU,IND"
    @AppStorage("compare.indicator") private var indicatorID = Indicator.gdpGrowth.id
    @State private var range: YearRange = .twenty
    @State private var indexed = false
    @State private var showPicker = false
    @State private var selectedYear: Int?

    private var selectedIDs: [String] { countriesRaw.split(separator: ",").map(String.init) }
    private var countries: [Country] { selectedIDs.compactMap(Country.with(id:)) }
    private var indicator: Indicator { Indicator.with(id: indicatorID) ?? .gdpGrowth }
    private var canIndex: Bool { indicator.unit != .percent }

    struct Point: Identifiable {
        let country: String
        let year: Int
        let value: Double
        var id: String { "\(country)-\(year)" }
    }

    private var points: [Point] {
        var out: [Point] = []
        for c in countries {
            var s = range.apply(store.series(c, indicator))
            if indexed && canIndex, let base = s.first?.value, base != 0 {
                s = s.map { Observation(year: $0.year, value: $0.value / base * 100) }
            }
            out += s.map { Point(country: c.name, year: $0.year, value: $0.value) }
        }
        return out
    }

    private var colorMap: (domain: [String], range: [Color]) {
        let names = countries.map(\.name)
        return (names, names.indices.map { Palette.series[$0 % Palette.series.count] })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    controls
                    chartCard
                    latestCard
                    statsCard
                    DataSourceFootnote()
                }
                .padding()
            }
            .navigationTitle("国家对比")
            .sheet(isPresented: $showPicker) {
                CountryMultiPicker(selection: Binding(
                    get: { selectedIDs },
                    set: { countriesRaw = $0.joined(separator: ",") }
                ))
            }
            .economyScreen()
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("指标").font(.subheadline.bold())
                Spacer()
                IndicatorPicker(title: "指标", selection: $indicatorID)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(countries.enumerated()), id: \.element.id) { i, c in
                        HStack(spacing: 4) {
                            Circle().fill(Palette.series[i % Palette.series.count]).frame(width: 8, height: 8)
                            Text(c.label).font(.caption)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.08), in: Capsule())
                    }
                    Button { showPicker = true } label: {
                        Label("选择", systemImage: "plus.circle").font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
            }
            Picker("范围", selection: $range) {
                ForEach(YearRange.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if canIndex {
                Toggle("指数化（起始年 = 100），比较相对变化", isOn: $indexed).font(.subheadline)
            }
        }
        .glassCard()
    }

    private var chartCard: some View {
        let pts = points
        let unit: IndicatorUnit = (indexed && canIndex) ? .lcuPerUSD : indicator.unit
        return VStack(alignment: .leading, spacing: 8) {
            Text(indicator.name + ((indexed && canIndex) ? "（指数）" : "")).font(.headline)
            if let y = selectedYear {
                let rows = pts.filter { $0.year == y }.sorted { $0.value > $1.value }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(String(y)) 年").font(.caption.bold())
                        ForEach(rows) { r in
                            Text("\(r.country)：\((indexed && canIndex) ? String(format: "%.1f", r.value) : Fmt.value(r.value, indicator.unit))")
                                .font(.caption.monospacedDigit())
                        }
                    }
                    .foregroundStyle(.secondary)
                }
            }
            if pts.isEmpty {
                EmptyHint()
            } else {
                Chart {
                    if indicator.unit == .percent { RuleMark(y: .value("零", 0.0)).foregroundStyle(.white.opacity(0.25)) }
                    ForEach(pts) { p in
                        LineMark(x: .value("年份", p.year), y: .value("值", p.value))
                            .foregroundStyle(by: .value("国家", p.country))
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    if let y = selectedYear {
                        RuleMark(x: .value("年份", y)).foregroundStyle(.white.opacity(0.4))
                    }
                }
                .chartForegroundStyleScale(domain: colorMap.domain, range: colorMap.range)
                .chartXSelection(value: $selectedYear)
                .chartLegend(position: .bottom)
                .yearAxis()
                .valueAxis(unit)
                .frame(height: 260)
            }
        }
        .glassCard()
    }

    private var latestCard: some View {
        let rows: [CountryValue] = countries.compactMap { c in store.latest(c, indicator).map { CountryValue(country: c, obs: $0) } }
            .sorted { $0.obs.value > $1.obs.value }
        return VStack(alignment: .leading, spacing: 8) {
            Text("最新值排名").font(.headline)
            if rows.isEmpty {
                EmptyHint()
            } else {
                Chart(rows) { r in
                    BarMark(x: .value("值", r.obs.value), y: .value("国家", r.country.label))
                        .foregroundStyle(by: .value("国家", r.country.name))
                        .cornerRadius(4)
                        .annotation(position: .trailing) {
                            Text(Fmt.value(r.obs.value, indicator.unit) + " ’" + String(String(r.obs.year).suffix(2)))
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                }
                .chartForegroundStyleScale(domain: colorMap.domain, range: colorMap.range)
                .chartLegend(.hidden)
                .chartXAxis(.hidden)
                .chartXScale(range: .plotDimension(endPadding: 80))
                .frame(height: CGFloat(rows.count) * 32)
            }
        }
        .glassCard()
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(range.rawValue)统计").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("国家").gridColumnAlignment(.leading)
                    Text("均值").gridColumnAlignment(.trailing)
                    Text("波动").gridColumnAlignment(.trailing)
                    Text("趋势/年").gridColumnAlignment(.trailing)
                }
                .font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(countries) { c in
                    let s = range.apply(store.series(c, indicator))
                    let m = Analytics.mean(s.map(\.value))
                    let sd = Analytics.stdDev(s.map(\.value))
                    let fit = Analytics.linearFit(s)
                    GridRow {
                        Text(c.label).lineLimit(1)
                        Text(m.map { Fmt.value($0, indicator.unit) } ?? "—")
                        Text(sd.map { indicator.unit == .percent ? String(format: "%.2f", $0) : Fmt.axis($0, indicator.unit) } ?? "—")
                        Text(trendString(fit, mean: m))
                    }
                    .font(.caption.monospacedDigit())
                }
            }
            Text("波动 = 标准差；趋势 = 线性回归斜率（百分比指标为每年变化的百分点，其他为每年变化占均值的比例）。")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .glassCard()
    }

    private func trendString(_ fit: Analytics.LinearFit?, mean: Double?) -> String {
        guard let fit else { return "—" }
        if indicator.unit == .percent { return Fmt.signed(fit.slope, digits: 2) }
        guard let mean, mean != 0 else { return "—" }
        return Fmt.signed(fit.slope / abs(mean) * 100) + "%"
    }
}

struct CountryMultiPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: [String]
    private let maxCount = 8

    var body: some View {
        NavigationStack {
            List {
                ForEach(Region.allCases) { region in
                    Section(region.rawValue) {
                        ForEach(Country.all.filter { $0.region == region }) { c in
                            Button {
                                toggle(c.id)
                            } label: {
                                HStack {
                                    Text(c.label).foregroundStyle(.primary)
                                    Spacer()
                                    if selection.contains(c.id) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.cyan)
                                    }
                                }
                            }
                            .disabled(!selection.contains(c.id) && selection.count >= maxCount)
                        }
                    }
                }
            }
            .navigationTitle("选择国家（最多 \(maxCount) 个）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) { Button("清空") { selection = [] } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggle(_ id: String) {
        if let i = selection.firstIndex(of: id) { selection.remove(at: i) }
        else if selection.count < maxCount { selection.append(id) }
    }
}

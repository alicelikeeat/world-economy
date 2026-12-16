import SwiftUI

// MARK: - 干预面板（AI 旁观时适度介入）
// 选一个动作 → 选集团（需要的话）→ 选国家（需要的话）→ 花干预点执行。

struct MeddleSheet: View {
    @ObservedObject var game: GameController
    @State private var kind: MeddleKind = .report
    @State private var group: String? = nil
    @State private var country: String? = nil
    @State private var search = ""

    static func groupColor(_ e: GameEngine, _ g: String) -> Color {
        if g == meddleSelfID { return GameColor.mint }
        let k = e.rival(g)?.color ?? 0
        return [GameColor.coral, GameColor.sky, GameColor.amber, GameColor.purple, Color(red: 0.6, green: 0.9, blue: 0.4), Color.pink][k % 6]
    }

    var body: some View {
        ScrollView {
            if let e = game.engine, let m = e.meddle {
                GlassGroup(spacing: 10) {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetTitle(title: "干预", subtitle: "你不能替任何集团做决定，但可以在背后推一把。")
                        pointsCard(e, m)
                        AIStrengthCard(game: game, e: e)
                        if m.level == .none {
                            Text("这局选的是纯旁观，没有干预点。下一局开局时可以选「适度」或「较多」。")
                                .font(.callout).glassText(.white.opacity(0.8))
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
                        } else {
                            actionGrid(e)
                            if kind.needsGroup { groupPicker(e) }
                            if kind.needsCountry { countryPicker(e) }
                            confirm(e)
                        }
                        if !m.log.isEmpty { logCard(m) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }

    // MARK: 干预点

    private func pointsCard(_ e: GameEngine, _ m: MeddleState) -> some View {
        let maxP = max(1, m.level.maxPoints)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "hand.point.up.left.fill").glassText(GameColor.amber)
                Text("\(Int(m.points))").font(.system(size: 34, weight: .heavy, design: .rounded)).monospacedDigit().glassText(GameColor.amber)
                Text("/ \(Int(m.level.maxPoints)) 点").font(.headline).glassText(.white.opacity(0.7))
                Spacer()
                Text("介入程度：\(m.level.name)").font(.caption.weight(.semibold)).glassText(.white.opacity(0.75))
                    .padding(.horizontal, 10).padding(.vertical, 5).gameCapsule()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(GameColor.amber.opacity(0.85)).frame(width: g.size.width * min(1, m.points / maxP))
                }
            }
            .frame(height: 6)
            Text(m.level == .none ? "纯旁观" : "\(m.level.detail)。这局已经干预 \(m.used) 次。")
                .font(.caption).glassText(.white.opacity(0.7))
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22, tint: GameColor.amber.opacity(0.25))
    }

    // MARK: 动作

    private func actionGrid(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("做什么").font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(MeddleKind.allCases) { k in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            kind = k
                            if !k.needsGroup { group = nil }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: k.symbol)
                                Text(k.title).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                Text("\(k.cost) 点").font(.caption2.weight(.bold)).monospacedDigit()
                            }
                            .glassText(kind == k ? GameColor.amber : .white)
                            Text(k.note).font(.caption2).glassText(.white.opacity(0.65))
                                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(10).frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                        .contentShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .gamePanel(18, tint: kind == k ? GameColor.amber.opacity(0.35) : nil, interactive: true)
                }
            }
        }
    }

    // MARK: 集团

    private func groupPicker(_ e: GameEngine) -> some View {
        let ids = [meddleSelfID] + e.rivalsAlive.map(\.id)
        return VStack(alignment: .leading, spacing: 8) {
            Text("对哪个集团").font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ids, id: \.self) { g in
                        let c = Self.groupColor(e, g)
                        Button { withAnimation { group = g } } label: {
                            VStack(spacing: 1) {
                                Text(g == meddleSelfID ? "暗流" : (e.rival(g)?.short ?? g)).font(.subheadline.weight(.heavy))
                                Text(g == meddleSelfID ? "灯塔的集团" : meddlePersonality(e.rival(g)?.personality ?? "")).font(.caption2).lineLimit(1)
                            }
                            .glassText(group == g ? c : .white)
                            .padding(.horizontal, 14).padding(.vertical, 8).contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .gameCapsule(tint: group == g ? c.opacity(0.5) : nil, interactive: true)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
    }

    // MARK: 国家

    private func suggestions(_ e: GameEngine) -> [String] {
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            return e.world.countries.filter { $0.name.contains(q) || $0.nameEn.localizedCaseInsensitiveContains(q) }.prefix(12).map(\.id)
        }
        func activity(_ id: String) -> Double {
            guard let i = e.idx(id) else { return 0 }
            return e.state.countries[i].penetration + e.rivalsAlive.reduce(0) { $0 + ($1.presence[id] ?? 0) }
        }
        var ids: [String]
        switch kind {
        case .report:
            if let g = group {
                if g == meddleSelfID {
                    ids = e.world.countries.filter { e.state.countries[$0.index].penetration > 0.02 }.map(\.id)
                    ids.sort { e.state.countries[e.idx($0)!].penetration > e.state.countries[e.idx($1)!].penetration }
                } else {
                    ids = (e.rival(g)?.presence ?? [:]).filter { $0.value > 0.02 }.sorted { $0.value > $1.value }.map(\.key)
                }
            } else { ids = [] }
        case .intel:
            ids = e.world.countries.indices.sorted { e.state.econ[$0].gdp > e.state.econ[$1].gdp }.prefix(20).map { e.world.countries[$0].id }
        default:
            ids = e.world.countries.map(\.id).filter { activity($0) > 0.02 }.sorted { activity($0) > activity($1) }
        }
        return Array(ids.prefix(12))
    }

    private func countryPicker(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind == .report ? "在哪个国家举报" : kind == .intel ? "哪个国家的门路" : "哪个国家").font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            TextField("搜索国家", text: $search)
                .textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 9).gameCapsule()
            let list = suggestions(e)
            if list.isEmpty {
                Text(kind.needsGroup && group == nil ? "先选一个集团" : "这里没有合适的国家，试试搜索")
                    .font(.caption).glassText(.white.opacity(0.6))
            }
            ForEach(list, id: \.self) { id in
                Button { country = id } label: {
                    HStack {
                        Text(e.name(id)).font(.subheadline.weight(.semibold)).glassText()
                        Spacer()
                        Text(detail(e, id)).font(.caption).monospacedDigit().glassText(.white.opacity(0.65))
                        if country == id { Image(systemName: "checkmark.circle.fill").glassText(GameColor.amber) }
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                GlassDivider()
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
    }

    private func detail(_ e: GameEngine, _ id: String) -> String {
        guard let i = e.idx(id) else { return "" }
        let mine = Int(e.state.countries[i].penetration * 100)
        let others = e.rivalsIn(id).count
        return "暗流 \(mine)% · 对手 \(others) 家"
    }

    // MARK: 执行

    private func confirm(_ e: GameEngine) -> some View {
        let reason = e.canMeddle(kind, group: kind.needsGroup ? group : nil, country: kind.needsCountry ? country : nil)
        return VStack(spacing: 6) {
            Button {
                if let err = game.meddle(kind, group: kind.needsGroup ? group : nil, country: kind.needsCountry ? country : nil) {
                    game.showToast(err)
                } else {
                    game.showToast("已经干预：\(kind.title)")
                    country = nil
                }
            } label: {
                Text("花 \(kind.cost) 点：\(kind.title)").font(.headline).glassText(reason == nil ? .white : .white.opacity(0.5))
                    .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .gameCapsule(tint: reason == nil ? GameColor.amber.opacity(0.6) : nil, interactive: true)
            if let reason {
                Text(reason).font(.caption).glassText(.white.opacity(0.65))
            }
        }
    }

    private func logCard(_ m: MeddleState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("你做过的干预").font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            ForEach(Array(m.log.reversed().prefix(8).enumerated()), id: \.offset) { _, l in
                Text(l).font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
    }
}

/// 对手集团的性格，显示成中文
private func meddlePersonality(_ p: String) -> String {
    switch p {
    case "aggressive": return "好斗"
    case "cautious": return "谨慎"
    case "expansion": return "爱扩张"
    default: return p
    }
}

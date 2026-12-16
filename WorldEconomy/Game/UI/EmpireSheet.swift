import SwiftUI

// MARK: - 帝国面板：代理人、股市、商战、城市据点
// 1.5 新玩法都在这里。四个分页用一条玻璃分段条切换。

enum EmpireTab: String, CaseIterable, Identifiable {
    case operatives, market, rivals, cities, underworld
    var id: String { rawValue }
    var title: String {
        switch self {
        case .operatives: return "代理人"
        case .market: return "股市"
        case .rivals: return "商战"
        case .cities: return "城市据点"
        case .underworld: return "江湖"
        }
    }
    var symbol: String {
        switch self {
        case .operatives: return "person.2.badge.key.fill"
        case .market: return "chart.line.uptrend.xyaxis"
        case .rivals: return "flag.2.crossed.fill"
        case .cities: return "building.2.fill"
        case .underworld: return "globe.asia.australia.fill"
        }
    }
    var tint: Color {
        switch self {
        case .operatives: return GameColor.purple
        case .market: return GameColor.mint
        case .rivals: return GameColor.coral
        case .cities: return GameColor.amber
        case .underworld: return GameColor.sky
        }
    }
}

struct EmpireSheet: View {
    @ObservedObject var game: GameController
    @State var tab: EmpireTab = .operatives
    @Namespace private var ns

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        SheetTitle(title: "帝国", subtitle: e.state.isSpectator ? "旁观模式：这些决定由 AI 替暗流做，你只管看。" : "人手、资本、对手和城市里的据点。")
                        tabBar
                        switch tab {
                        case .operatives: OperativesPane(game: game, e: e)
                        case .market: MarketPane(game: game, e: e)
                        case .rivals: RivalsPane(game: game, e: e)
                        case .cities: CitiesPane(game: game, e: e)
                        case .underworld: UnderworldPane(game: game, e: e)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                    .disabled(e.state.isSpectator)
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(EmpireTab.allCases) { t in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { tab = t }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.symbol).font(.system(size: 15, weight: .semibold))
                        Text(t.title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .glassText(tab == t ? t.tint : .white.opacity(0.75))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        if tab == t {
                            Capsule().fill(t.tint.opacity(0.16))
                                .overlay(Capsule().strokeBorder(t.tint.opacity(0.5), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .gameCapsule(interactive: true)
    }
}

// MARK: 共用小件

private extension View {
    func empireCard(tint: Color? = nil) -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22, tint: tint)
    }
}

private struct PaneHeader: View {
    let title: String
    let symbol: String
    let color: Color
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).glassText(color)
            Text(title).font(.headline).glassText()
            Spacer()
            if let trailing { Text(trailing).font(.caption.weight(.semibold)).monospacedDigit().glassText(.white.opacity(0.7)) }
        }
    }
}

private struct MiniGlassButton: View {
    let title: String
    var enabled = true
    var tint: Color? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.caption.weight(.semibold)).lineLimit(1).glassText(enabled ? .white : .white.opacity(0.45))
                .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .gameCapsule(tint: enabled ? tint : nil, interactive: true)
    }
}

private struct Pill: View {
    let text: String
    var symbol: String? = nil
    var color: Color = .white
    var body: some View {
        Group {
            if let symbol { Label(text, systemImage: symbol) } else { Text(text) }
        }
        .font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).glassText(color)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .gameCapsule()
    }
}

/// 玻璃小折线（股价）
struct GlassSparkline: View {
    let values: [Double]
    let color: Color
    var body: some View {
        GeometryReader { g in
            let v = values.suffix(90)
            let lo = v.min() ?? 0, hi = v.max() ?? 1
            let span = max(1e-9, hi - lo)
            let pts = v.enumerated().map { i, x in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(1, v.count - 1)),
                        y: g.size.height * (1 - CGFloat((x - lo) / span)))
            }
            ZStack {
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: pts.last?.x ?? 0, y: g.size.height))
                }
                .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f)
                    pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .shadow(color: color.opacity(0.6), radius: 3)
            }
        }
    }
}

// MARK: 代理人

private struct OperativesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var sending: Operative?

    var body: some View {
        VStack(spacing: 12) {
            team
            recruitsCard
        }
        .confirmationDialog(sending.map { "派\($0.codename)去做什么？" } ?? "", isPresented: Binding(get: { sending != nil }, set: { if !$0 { sending = nil } }), titleVisibility: .visible) {
            if let o = sending {
                ForEach(e.opDef.missions) { m in
                    let target = missionTarget(o, m.id)
                    let reason = e.canSend(o.id, m.id, target: target)
                    Button("\(m.name) · \(e.name(target)) · 成功率 \(Int(e.missionChance(o, m.id, target: target) * 100))%\(reason.map { "（\($0)）" } ?? "")") {
                        if let reason { game.showToast(reason) } else { game.mutate { _ = $0.send(o.id, m.id, target: target, rival: rivalFor(o, m.id)) } }
                    }
                }
                Button("取消", role: .cancel) {}
            }
        } message: {
            if let o = sending { let s = e.opDef.specialty(o.specialty); Text("\(s.name)：\(s.text)") }
        }
    }

    private func missionTarget(_ o: Operative, _ kind: String) -> String {
        guard kind == "branch" else { return o.country }
        let nbs = [o.country] + (e.def(o.country)?.neighbors ?? [])
        return nbs.min { (e.cstate($0)?.penetration ?? 1) < (e.cstate($1)?.penetration ?? 1) } ?? o.country
    }

    private func rivalFor(_ o: Operative, _ kind: String) -> String? {
        guard kind == "sabotage" || kind == "intel" || kind == "infiltrate" else { return nil }
        return e.rivalsIn(o.country).first?.id ?? e.rivalsAlive.first?.id
    }

    private var team: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "你的人", symbol: "person.2.fill", color: GameColor.purple, trailing: "\(e.activeOperatives.count)/\(e.opDef.maxCount)")
            Text("代理人在当地替你跑腿：律师压警觉，黑客抹痕迹，海关内线少被查，金融高手帮你洗钱。待命时就有被动效果，派出去能开分部、洗钱、打探、截胡对手。魅力特工能策反当地官员，间谍能渗透对手、反侦察，帮你甩掉追兵。忠诚低了会被对手挖走，甚至向警方告密。")
                .font(.caption).glassText(.white.opacity(0.75))
            if e.operatives.isEmpty {
                Text("还没有雇人。下面是这个月能找到的人选。").font(.caption).glassText(.white.opacity(0.6))
            }
            ForEach(e.operatives) { o in row(o) }
        }
        .empireCard(tint: GameColor.purple)
    }

    private func statusText(_ o: Operative) -> (String, Color) {
        switch o.status {
        case .idle: return ("待命 · \(e.name(o.country))", GameColor.mint)
        case .mission:
            let m = o.mission.flatMap { e.opDef.mission($0.kind) }
            let left = max(0, (o.mission?.endsDay ?? 0) - e.state.dayInt)
            return ("\(m?.name ?? "任务")中 · 还有 \(left) 天", GameColor.amber)
        case .arrested: return ("被捕 · \(e.name(o.country))", GameColor.coral)
        case .defected: return ("已叛变", GameColor.coral)
        }
    }

    private func row(_ o: Operative) -> some View {
        let s = e.opDef.specialty(o.specialty)
        let st = statusText(o)
        let loyal = o.loyalty >= 60 ? GameColor.mint : o.loyalty >= 35 ? GameColor.amber : GameColor.coral
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: s.symbol).font(.system(size: 14, weight: .bold)).glassText(GameColor.purple)
                    .frame(width: 34, height: 34).gameGlass(Circle(), tint: GameColor.purple)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(o.codename).font(.subheadline.weight(.bold)).glassText()
                        Text(s.name).font(.caption2.weight(.semibold)).glassText(GameColor.purple)
                    }
                    Text(st.0).font(.caption2).glassText(st.1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("身手 \(Int(o.skill * 100))").font(.caption2.weight(.semibold)).monospacedDigit().glassText()
                    Text("日薪 \(Money.format(o.salary))").font(.caption2).monospacedDigit().glassText(.white.opacity(0.65))
                }
            }
            HStack(spacing: 8) {
                Text("忠诚").font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: o.loyalty / 100, color: loyal, height: 6)
                Text("\(Int(o.loyalty))").font(.caption2.weight(.bold)).monospacedDigit().glassText(loyal).frame(width: 24, alignment: .trailing)
            }
            if o.status == .idle {
                HStack(spacing: 6) {
                    MiniGlassButton(title: "派任务", tint: GameColor.amber) { sending = o }
                    MiniGlassButton(title: "加薪 \(Money.format(e.raiseCost(o)))", enabled: e.state.cash >= e.raiseCost(o), tint: GameColor.mint) {
                        game.mutate { _ = $0.raise(o.id) }
                    }
                    Spacer()
                    MiniGlassButton(title: "解雇") { game.mutate { $0.dismiss(o.id) } }
                }
            } else if o.status == .arrested || o.status == .defected {
                MiniGlassButton(title: "从名单划掉") { game.mutate { $0.dismiss(o.id) } }
            }
        }
        .padding(10)
        .gamePanel(16)
    }

    private var recruitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "可招的人", symbol: "person.badge.plus", color: GameColor.amber,
                       trailing: "\(max(0, e.opDef.refreshDays - (e.state.dayInt - (e.state.recruitsDay ?? 0)))) 天后换一批")
            ForEach(e.recruits) { o in
                let s = e.opDef.specialty(o.specialty)
                let reason = e.canHire(o)
                HStack(spacing: 10) {
                    Image(systemName: s.symbol).font(.system(size: 13, weight: .bold)).glassText(GameColor.amber)
                        .frame(width: 30, height: 30).gameGlass(Circle(), tint: GameColor.amber)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(o.codename) · \(s.name)").font(.footnote.weight(.semibold)).glassText()
                        Text("\(e.name(o.country)) · 身手 \(Int(o.skill * 100)) · 日薪 \(Money.format(o.salary))").font(.caption2).monospacedDigit().glassText(.white.opacity(0.7))
                    }
                    Spacer(minLength: 4)
                    MiniGlassButton(title: "雇 \(Money.format(e.hireCost(o)))", enabled: reason == nil, tint: GameColor.amber) {
                        if let reason { game.showToast(reason) } else { game.mutate { _ = $0.hire(o.id) } }
                    }
                }
            }
            if e.recruits.isEmpty { Text("这个月没找到合适的人。").font(.caption).glassText(.white.opacity(0.6)) }
        }
        .empireCard(tint: GameColor.amber)
    }
}

// MARK: 股市

private struct MarketPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var amount: Double = 10

    var body: some View {
        VStack(spacing: 12) {
            summary
            launderCard
            ForEach(e.market.stocks.filter { !$0.delisted }) { s in stockRow(s) }
        }
    }

    private var summary: some View {
        let profit = e.market.positions.reduce(0) { $0 + e.positionProfit($1) }
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "持仓", symbol: "briefcase.fill", color: GameColor.mint, trailing: "市值 \(Money.format(e.portfolioValue))")
            Text("各国指数跟着真实的经济增速走，严查、关税战和你的走私会压低当地指数；对手集团也上了市。看好就买，看坏就做空（每天付借券费）。手续费 \(String(format: "%.1f", e.tradeFee * 100))%。")
                .font(.caption).glassText(.white.opacity(0.75))
            HStack {
                Text("浮动盈亏").font(.caption).glassText(.white.opacity(0.7))
                Spacer()
                Text(Money.format(profit)).font(.subheadline.weight(.bold)).monospacedDigit().glassText(profit >= 0 ? GameColor.mint : GameColor.coral)
            }
            HStack(spacing: 6) {
                Text("每笔").font(.caption).glassText(.white.opacity(0.7))
                ForEach([5.0, 10, 25, 50], id: \.self) { v in
                    Button { amount = v } label: {
                        Text(Money.format(v)).font(.caption.weight(.semibold)).glassText(amount == v ? GameColor.mint : .white.opacity(0.75))
                            .padding(.horizontal, 9).padding(.vertical, 5).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .gameCapsule(tint: amount == v ? GameColor.mint : nil, interactive: true)
                }
            }
        }
        .empireCard(tint: GameColor.mint)
    }

    private var launderCard: some View {
        let cd = e.launderCooldownLeft
        let amt = min(40, max(5, (e.state.cash * 0.3).rounded()))
        let reason = e.canLaunder(amt)
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "借股市洗钱", symbol: "drop.degreesign.fill", color: GameColor.sky)
            Text("把走私来的钱在股市里过几手，损耗 \(Int(e.launderFee * 100))%（有待命的金融高手更低），全球执法压力会降一些，总部的税务监管也会松一点。每 \(e.marketDef.launderCooldown) 天只能做一次。")
                .font(.caption).glassText(.white.opacity(0.75))
            HStack {
                Text(cd > 0 ? "还要等 \(cd) 天" : "这次洗 \(Money.format(amt))").font(.caption.weight(.semibold)).glassText(cd > 0 ? .white.opacity(0.6) : GameColor.sky)
                Spacer()
                MiniGlassButton(title: "洗钱", enabled: reason == nil, tint: GameColor.sky) {
                    if let reason { game.showToast(reason) } else { game.mutate { _ = $0.launder(amt) }; game.showToast("洗白了 \(Money.format(amt * (1 - e.launderFee)))") }
                }
            }
        }
        .empireCard(tint: GameColor.sky)
    }

    private func stockRow(_ s: Stock) -> some View {
        let first = s.history.suffix(30).first ?? s.price
        let chg = first > 0 ? (s.price - first) / first : 0
        let c = chg >= 0 ? GameColor.mint : GameColor.coral
        let pos = e.position(s.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if s.rival { Image(systemName: "flag.2.crossed.fill").font(.caption2).glassText(GameColor.coral) }
                        Text(s.name).font(.footnote.weight(.bold)).lineLimit(1).glassText()
                    }
                    Text(String(format: "%.2f  %@%.1f%%（30 天）", s.price, chg >= 0 ? "+" : "", chg * 100)).font(.caption2).monospacedDigit().glassText(c)
                }
                Spacer(minLength: 6)
                GlassSparkline(values: s.history, color: c).frame(width: 90, height: 30)
            }
            HStack(spacing: 6) {
                if let p = pos {
                    let pr = e.positionProfit(p)
                    Pill(text: p.shares > 0 ? "多 \(Money.format(p.shares * s.price))" : "空 \(Money.format(-p.shares * s.price))",
                         symbol: p.shares > 0 ? "arrow.up.right" : "arrow.down.right", color: p.shares > 0 ? GameColor.mint : GameColor.coral)
                    Text(Money.format(pr)).font(.caption2.weight(.bold)).monospacedDigit().glassText(pr >= 0 ? GameColor.mint : GameColor.coral)
                }
                Spacer()
                let buyR = e.canTrade(s.id, amount: amount)
                MiniGlassButton(title: "买入", enabled: buyR == nil, tint: GameColor.mint) {
                    if let buyR { game.showToast(buyR) } else { game.mutate { _ = $0.buyStock(s.id, amount: amount) } }
                }
                let shortR = e.canShort(s.id, amount: amount)
                MiniGlassButton(title: "做空", enabled: shortR == nil, tint: GameColor.coral) {
                    if let shortR { game.showToast(shortR) } else { game.mutate { _ = $0.shortStock(s.id, amount: amount) } }
                }
                if pos != nil {
                    MiniGlassButton(title: "平仓") { game.mutate { _ = $0.closePosition(s.id) } }
                }
            }
        }
        .padding(10)
        .gamePanel(16)
    }
}

// MARK: 商战

private struct RivalsPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine

    var body: some View {
        VStack(spacing: 12) {
            StandingsCard(e: e)
            ForEach(e.rivals.filter { $0.relation != .acquired && $0.relation != .destroyed }) { r in rivalCard(r) }
            let gone = e.rivals.filter { $0.relation == .acquired || $0.relation == .destroyed }
            if !gone.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    PaneHeader(title: "已经出局", symbol: "xmark.seal.fill", color: .white.opacity(0.6))
                    ForEach(gone) { r in
                        Text("\(r.name) · \(r.relation == .acquired ? "被你收购" : "倒闭了")").font(.caption).glassText(.white.opacity(0.6))
                    }
                }
                .empireCard()
            }
        }
    }

    static func color(_ k: Int) -> Color {
        [GameColor.coral, GameColor.sky, GameColor.amber, GameColor.purple, Color(red: 0.6, green: 0.9, blue: 0.4), Color.pink][k % 6]
    }

    private func rivalCard(_ r: RivalGroup) -> some View {
        let c = Self.color(r.color)
        let shared = e.sharedCountries(r)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(r.short).font(.system(size: 15, weight: .heavy)).glassText(c)
                    .frame(width: 38, height: 38).gameGlass(Circle(), tint: c)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(r.name).font(.subheadline.weight(.bold)).glassText()
                        if r.relation == .allied { Pill(text: "盟友", symbol: "hands.clap.fill", color: GameColor.mint) }
                    }
                    Text("总部 \(e.name(r.hq)) · \(Self.personality(r.personality)) · \(e.rivalShare(r)) 个分部").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Money.format(e.rivalValuation(r))).font(.caption.weight(.bold)).monospacedDigit().glassText()
                    Text("估值").font(.caption2).glassText(.white.opacity(0.6))
                }
            }
            HStack(spacing: 8) {
                Text("敌意").font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: min(1, r.grudge / 100), color: GameColor.coral, height: 6)
                Text("被查").font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: r.heat / 100, color: GameColor.amber, height: 6)
            }
            if let m = r.lastMove { Text("最近：\(m)").font(.caption2).glassText(.white.opacity(0.75)) }
            Text(shared.isEmpty ? "你们还没在同一个国家碰面。" : "在 \(shared.prefix(4).map(e.name).joined(separator: "、"))\(shared.count > 4 ? " 等 \(shared.count) 国" : "") 和你抢生意。")
                .font(.caption2).glassText(shared.isEmpty ? .white.opacity(0.55) : GameColor.amber)
            HStack(spacing: 6) {
                action("压价反击", e.canCounter(r.id), GameColor.amber) { _ = $0.counter(r.id) }
                action("举报", e.canReport(r.id), GameColor.coral) { _ = $0.report(r.id) }
                action("结盟 \(Money.format(e.allyCost(r)))", e.canAlly(r.id), GameColor.mint) { _ = $0.ally(r.id) }
                action("收购 \(Money.format(e.acquireCost(r)))", e.canAcquire(r.id), GameColor.purple) { _ = $0.acquire(r.id) }
            }
        }
        .empireCard(tint: c)
    }

    private func action(_ t: String, _ reason: String?, _ tint: Color, _ f: @escaping (inout GameEngine) -> Void) -> some View {
        MiniGlassButton(title: t, enabled: reason == nil, tint: tint) {
            if let reason { game.showToast(reason) } else { game.mutate(f) }
        }
    }

    static func personality(_ p: String) -> String {
        switch p {
        case "aggressive": return "好斗"
        case "cautious": return "谨慎"
        default: return "爱扩张"
        }
    }
}

/// 排行榜：你的集团和对手（旁观模式的主角）
struct StandingsCard: View {
    let e: GameEngine
    var compact = false

    var body: some View {
        let rows = e.standings
        let top = max(1, rows.map(\.value).max() ?? 1)
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if !compact {
                PaneHeader(title: "势力排行", symbol: "trophy.fill", color: GameColor.amber,
                           trailing: "目标 \(e.difficulty.targetCountries) 个分部")
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                let c = r.me ? GameColor.amber : RivalsPane.color(e.rivals.first { $0.name == r.name }?.color ?? i)
                HStack(spacing: 8) {
                    Text("\(i + 1)").font(.caption.weight(.heavy)).monospacedDigit().glassText(c).frame(width: 14)
                    Text(r.name).font(.caption.weight(.semibold)).lineLimit(1).glassText(r.alive ? .white : .white.opacity(0.4))
                        .frame(width: compact ? 74 : 96, alignment: .leading)
                    GlassMeter(value: r.value / top, color: r.alive ? c : .gray, height: compact ? 5 : 7)
                    Text("\(r.countries)").font(.caption2.weight(.bold)).monospacedDigit().glassText(.white.opacity(0.8)).frame(width: 20, alignment: .trailing)
                }
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gamePanel(compact ? 18 : 22, tint: compact ? nil : GameColor.amber)
    }
}

// MARK: 城市据点

private struct CitiesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine

    private var groups: [(key: String, country: String, city: String, houses: [Safehouse], facilities: [Facility])] {
        var keys: [String: (String, String)] = [:]
        for h in e.state.safehouses { let c = h.city ?? e.name(h.country); keys["\(h.country)|\(c)"] = (h.country, c) }
        for f in e.facilities { keys["\(f.country)|\(f.city)"] = (f.country, f.city) }
        return keys.map { k, v in
            (k, v.0, v.1, e.state.safehouses.filter { $0.country == v.0 && ($0.city ?? e.name($0.country)) == v.1 },
             e.facilities.filter { $0.country == v.0 && $0.city == v.1 })
        }
        .sorted { ($0.houses.count + $0.facilities.count, $1.key) > ($1.houses.count + $1.facilities.count, $0.key) }
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PaneHeader(title: "据点", symbol: "building.2.fill", color: GameColor.amber,
                           trailing: "安全屋 \(e.state.safehouses.count) · 设施 \(e.facilities.count)")
                Text("每座城市都能放好几间安全屋，还能开货仓、掩护公司、码头仓位和车队站。同一座城的安全屋越多，包围圈越难合拢；同国内搬家又快又便宜。在地图上点一个国家，就能挑城市新建。")
                    .font(.caption).glassText(.white.opacity(0.75))
                ForEach(e.cfg.business.facilities) { f in
                    HStack(spacing: 8) {
                        Image(systemName: f.symbol).font(.caption.weight(.bold)).glassText(GameColor.amber).frame(width: 18)
                        Text("\(f.name)：\(f.text)").font(.caption2).glassText(.white.opacity(0.8))
                    }
                }
            }
            .empireCard(tint: GameColor.amber)
            ForEach(groups, id: \.key) { g in cityCard(g.country, g.city, g.houses, g.facilities) }
        }
    }

    private func cityCard(_ country: String, _ city: String, _ houses: [Safehouse], _ facs: [Facility]) -> some View {
        let alert = e.cstate(country)?.alert ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(city).font(.subheadline.weight(.bold)).glassText()
                Text(e.name(country)).font(.caption2).glassText(.white.opacity(0.65))
                Spacer()
                if OfflinePackManager.shared.has(country: country, city: city) {
                    Pill(text: "离线地图", symbol: "map.fill", color: GameColor.mint)
                }
                Pill(text: "警觉 \(Int(alert))", color: GameColor.alert(alert))
            }
            CitySnapshotThumb(country: country, city: city, height: 96)
            ForEach(houses) { h in
                let here = e.state.agent.houseID == h.id
                HStack(spacing: 8) {
                    Image(systemName: here ? "light.beacon.max.fill" : "house.fill").font(.caption.weight(.bold))
                        .glassText(here ? GameColor.amber : GameColor.purple)
                        .frame(width: 26, height: 26).gameGlass(Circle(), tint: here ? GameColor.amber : GameColor.purple)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(e.houseName(h)).font(.caption.weight(.semibold)).glassText()
                        Text(here ? "灯塔在这里 · 藏款 \(Money.format(h.stash))" : "藏款 \(Money.format(h.stash))").font(.caption2).glassText(.white.opacity(0.65))
                    }
                    Spacer()
                    MiniGlassButton(title: "藏钱", enabled: e.state.cash > 1) {
                        game.mutate { $0.stash(house: h.id, amount: max(1, ($0.state.cash * 0.25).rounded())) }
                    }
                    if h.stash > 0 { MiniGlassButton(title: "取出") { game.mutate { $0.stash(house: h.id, amount: -h.stash) } } }
                    if !here {
                        let reason = e.canMove(toHouse: h.id)
                        MiniGlassButton(title: "转移", enabled: reason == nil, tint: GameColor.purple) {
                            if let reason { game.showToast(reason) } else { game.mutate { _ = $0.moveAgent(toHouse: h.id) } }
                        }
                    }
                }
            }
            if !facs.isEmpty {
                HStack(spacing: 6) {
                    ForEach(facs) { f in
                        let d = e.cfg.business.facility(f.kind)
                        Pill(text: d?.name ?? f.kind, symbol: d?.symbol, color: GameColor.amber)
                    }
                }
            }
        }
        .empireCard()
    }
}


// MARK: 江湖：通缉、战区、势力、合作、外星站

private struct UnderworldPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var askContraband = false

    var body: some View {
        VStack(spacing: 12) {
            if e.ex.wanted { wantedCard }
            arrangements
            warCard
            contrabandCard
            alienCard
        }
        .confirmationDialog("碰违禁品？", isPresented: $askContraband, titleVisibility: .visible) {
            Button("我想清楚了（影响力 \(Int(e.exDef.contraband.unlockInfluence))）", role: .destructive) {
                game.mutate { _ = $0.unlockContraband() }
            }
            Button("算了", role: .cancel) {}
        } message: {
            Text("违禁品只能走私。每送到一批，当地经济和你的声望都会受损。只要被查到一次，就会被全球通缉，很可能输掉这一局。")
        }
    }

    private var wantedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "红色通缉", symbol: "exclamationmark.octagon.fill", color: GameColor.coral, trailing: "第 \(e.wantedDays) 天")
            Text("全世界的警察都在找你。执法压力每天都在涨，追捕至少是二级，包围圈收得比平时快得多。")
                .font(.caption).glassText(.white.opacity(0.85))
            Text("想撤销通缉：先停掉所有违禁品航线，然后伪造一次死亡；或者撑过 \(e.exDef.contraband.liftAfterDays) 天，并把执法压力压到 \(Int(e.exDef.contraband.liftBelowEnforcement)) 以下。")
                .font(.caption2).glassText(GameColor.coral.opacity(0.9))
        }
        .empireCard(tint: GameColor.coral)
    }

    private var arrangements: some View {
        let day = e.state.dayInt
        let powers = e.ex.powers.filter { $0.value.endsDay > day }.sorted { $0.key < $1.key }
        let deals = e.ex.deals.filter { $0.value.endsDay > day }.sorted { $0.key < $1.key }
        let bribes = e.ex.bribes.filter { $0.value > day }.sorted { $0.key < $1.key }
        let none = powers.isEmpty && deals.isEmpty && bribes.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "关系网", symbol: "point.3.connected.trianglepath.dotted", color: GameColor.sky, trailing: "\(powers.count + deals.count + bribes.count) 处")
            if none {
                Text("还没有打点任何关系。在地图上点一个国家，可以打点海关、请地方势力保护，或者和政府部门签合作。腐败越重的国家，打点越便宜，但也更容易踩到钓鱼执法。")
                    .font(.caption).glassText(.white.opacity(0.75))
            }
            ForEach(deals, id: \.key) { kv in line("building.columns.fill", "\(kv.value.name) · \(e.name(kv.key))", "合规货物关税减半", kv.value.endsDay - day, GameColor.mint) }
            ForEach(powers, id: \.key) { kv in line("shield.lefthalf.filled", "\(kv.value.name) · \(e.name(kv.key))", "少被查扣、少被劫、追捕时有人掩护", kv.value.endsDay - day, GameColor.amber) }
            ForEach(bribes, id: \.key) { kv in line("banknote.fill", "\(e.name(kv.key)) 海关", "这里的海关睁一只眼闭一只眼", kv.value - day, GameColor.purple) }
        }
        .empireCard(tint: GameColor.sky)
    }

    private func line(_ symbol: String, _ title: String, _ text: String, _ left: Int, _ c: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).glassText(c)
                .frame(width: 30, height: 30).gameGlass(Circle(), tint: c)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).glassText()
                Text(text).font(.caption2).glassText(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text("\(left) 天").font(.caption.weight(.semibold)).monospacedDigit().glassText(left < 20 ? GameColor.amber : .white.opacity(0.8))
        }
    }

    private var warCard: some View {
        let day = e.state.dayInt
        let w = e.exDef.warZone
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "战区", symbol: "flame.fill", color: GameColor.coral, trailing: "\(e.ex.wars.count) 处")
            Text("战火里物资奇缺，货送到能卖 \(String(format: "%.1f", w.priceMult)) 倍价钱，但每趟有 \(Int(w.lossChance * 100))% 的机会被炮火吞掉。请护航或地方势力能降低损失。")
                .font(.caption).glassText(.white.opacity(0.75))
            if e.ex.wars.isEmpty {
                Text("现在世界还算太平。").font(.caption2).glassText(.white.opacity(0.6))
            }
            ForEach(e.ex.wars, id: \.id) { z in
                line("flame.fill", "\(z.title) · \(e.name(z.country))", "去这里的航线按战区算", max(0, z.endsDay - day), GameColor.coral)
            }
        }
        .empireCard(tint: e.ex.wars.isEmpty ? nil : GameColor.coral)
    }

    private var contrabandCard: some View {
        let cid = e.exDef.contraband.goodID
        let n = e.state.routes.filter { $0.goodID == cid }.count
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "违禁品", symbol: "exclamationmark.triangle.fill", color: GameColor.coral, trailing: e.contrabandUnlocked ? "\(n) 条航线" : "未碰")
            Text("利润是普通货物的好几倍，代价也一样。被查到一次就是全球通缉；送到的每一批都会拖垮当地社区和经济，你的民间声望会下降。成就墙上有为这条路准备的勋章，但很少有人活着拿到。")
                .font(.caption).glassText(.white.opacity(0.8))
            if !e.contrabandUnlocked {
                let reason = e.canUnlockContraband()
                MiniGlassButton(title: reason ?? "了解代价并解锁", enabled: reason == nil, tint: GameColor.coral) {
                    if let reason { game.showToast(reason) } else { askContraband = true }
                }
            }
        }
        .empireCard(tint: GameColor.coral.opacity(0.6))
    }

    private var alienCard: some View {
        let a = e.exDef.alien
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: e.ex.alienContact ? a.stationName : "未知信号", symbol: "sparkles", color: GameColor.mint,
                       trailing: e.ex.alienContact ? "交易 \(e.ex.alienTrades) 次" : nil)
            if e.ex.alienContact {
                Text("南太平洋深处的这个站点愿意和你做生意。发一船货过去，\(a.shipDays) 天后会带回一样这颗星球上没有的东西，或者三倍的钱。")
                    .font(.caption).glassText(.white.opacity(0.8))
                if let left = e.alienShipLeft {
                    Text("货船还在路上，\(left) 天后回来").font(.caption.weight(.semibold)).glassText(GameColor.mint)
                } else {
                    let reason = e.canShipAlien()
                    MiniGlassButton(title: reason ?? "发一船货 · \(Money.format(a.shipCost))", enabled: reason == nil, tint: GameColor.mint) {
                        if let reason { game.showToast(reason) } else { game.mutate { _ = $0.shipAlien() } }
                    }
                }
                ForEach(e.ex.boons, id: \.self) { id in
                    if let b = e.exDef.boon(id) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "sparkle").glassText(GameColor.mint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(b.name).font(.caption.weight(.semibold)).glassText()
                                Text(b.text).font(.caption2).glassText(.white.opacity(0.7))
                            }
                        }
                    }
                }
            } else {
                Text("偶尔有船员说，在南太平洋最偏僻的海域听到过奇怪的信号。也许生意做大了，它会自己找上门。")
                    .font(.caption).glassText(.white.opacity(0.7))
            }
        }
        .empireCard(tint: e.ex.alienContact ? GameColor.mint : nil)
    }
}

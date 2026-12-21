import SwiftUI

// MARK: - 1.14 太空篇的界面
// 每一块都是单独的小 View，body 里不嵌太深（1.13.1 的闪退就是视图类型套得太深）。

enum SpaceTab: String, CaseIterable, Identifiable {
    case map, colonies, flights, pad, states
    var id: String { rawValue }
    var title: String {
        switch self {
        case .map: return LS("星图")
        case .colonies: return LS("星城")
        case .flights: return LS("航班")
        case .pad: return LS("发射场")
        case .states: return LS("国家")
        }
    }
    var symbol: String {
        switch self {
        case .map: return "sparkles"
        case .colonies: return "building.2.fill"
        case .flights: return "airplane.departure"
        case .pad: return "flame.fill"
        case .states: return "flag.fill"
        }
    }
}

enum SpaceColor {
    static func body(_ b: SpaceBodyDef) -> Color { Color(red: b.color[0], green: b.color[1], blue: b.color[2]) }
    static func heat(_ v: Double) -> Color { v >= 60 ? GameColor.coral : v >= 30 ? GameColor.amber : GameColor.mint }
}

// MARK: 面板

struct SpaceSheet: View {
    @ObservedObject var game: GameController
    @State var tab: SpaceTab
    @State private var launching: String?
    @State private var path: [String]
    /// 截图用：打开时直接进到某颗星球、或者直接弹出发射单
    static var demoPlanet: String?
    static var demoLaunch: String?

    init(game: GameController, tab: SpaceTab) {
        self.game = game
        _tab = State(initialValue: tab)
        _path = State(initialValue: Self.demoPlanet.map { [$0] } ?? [])
        _launching = State(initialValue: Self.demoLaunch)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if let e = game.engine, e.isSpaceGame, let d = e.spaceDef {
                    VStack(spacing: 12) {
                        AnyView(SpaceHeaderCard(e: e))
                        AnyView(SpaceTabBar(tab: $tab))
                        AnyView(content(e, d))
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                } else {
                    Text(LS("这局不是太空篇")).font(.headline).glassText().padding(.top, 60)
                }
            }
            .navigationTitle(LS("太空"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in
                if id == "corona" { AnyView(CoronaPage(game: game)) } else { AnyView(SpacePlanetPage(game: game, bodyID: id)) }
            }
            .sheet(item: Binding(get: { launching.map { LaunchTarget(id: $0) } }, set: { launching = $0?.id })) { t in
                LaunchSheet(game: game, colony: t.id.isEmpty ? nil : t.id)
                    .presentationDetents([.large])
                    .legacySheetGlass()
            }
        }
    }

    private func content(_ e: GameEngine, _ d: SpaceDef) -> AnyView {
        switch tab {
        case .map: return AnyView(SpaceMapPane(e: e, d: d))
        case .colonies: return AnyView(SpaceColoniesPane(game: game, e: e, d: d, launch: { launching = $0 }))
        case .flights: return AnyView(SpaceFlightsPane(e: e, d: d, launch: { launching = "" }))
        case .pad: return AnyView(SpacePadPane(game: game, e: e, d: d))
        case .states: return AnyView(SpaceStatesPane(game: game, e: e, d: d))
        }
    }
}

struct LaunchTarget: Identifiable { let id: String }

struct SpaceTabBar: View {
    @Binding var tab: SpaceTab
    var body: some View {
        HStack(spacing: 6) {
            ForEach(SpaceTab.allCases) { t in
                Button { tab = t } label: {
                    Label(t.title, systemImage: t.symbol).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .glassText(tab == t ? GameColor.sky : .white.opacity(0.8))
                        .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: tab == t ? GameColor.sky : nil, interactive: true)
            }
        }
    }
}

struct SpaceHeaderCard: View {
    let e: GameEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "airplane.departure").font(.title2).glassText(GameColor.sky)
                    .frame(width: 52, height: 52).gameGlass(Circle(), tint: GameColor.sky)
                VStack(alignment: .leading, spacing: 3) {
                    Text(LS("太空篇")).font(.title2.bold()).glassText()
                    Text(LS("{0} · {1}", e.launchSiteName, LD(e.name(e.space?.site ?? e.state.hq)))).font(.footnote).glassText(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
            }
            AnyView(SpaceGoalMeters(e: e))
        }
        .sheetCard(tint: GameColor.sky)
    }
}

struct SpaceGoalMeters: View {
    let e: GameEngine
    var body: some View {
        let s = e.space
        let posts = e.spaceGoalOutposts.count
        let bodies = e.spaceGoalBodies
        let rev = s?.revenue ?? 0
        let postLabel = e.spaceWinLevel > 1 ? LS("{0} 级以上的前哨", e.spaceWinLevel) : LS("有前哨的星城")
        return VStack(alignment: .leading, spacing: 6) {
            HStack { Text(postLabel).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(posts) / \(e.spaceWinColonies)").font(.caption.bold()).monospacedDigit().glassText(GameColor.mint) }
            GlassMeter(value: Double(posts) / Double(max(1, e.spaceWinColonies)), color: GameColor.mint)
            HStack { Text(LS("这些前哨分布的星球")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(bodies) / \(e.spaceWinBodies)").font(.caption.bold()).monospacedDigit().glassText(GameColor.amber) }
            GlassMeter(value: Double(bodies) / Double(max(1, e.spaceWinBodies)), color: GameColor.amber)
            HStack { Text(LS("太空营收")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(Money.format(rev)) / \(Money.format(e.spaceRevenueTarget))").font(.caption.bold()).monospacedDigit().glassText(GameColor.sky) }
            GlassMeter(value: rev / max(1, e.spaceRevenueTarget), color: GameColor.sky)
        }
    }
}

/// 世界面板里的胜利目标（太空篇换成这张）
struct SpaceGoalCard: View {
    let e: GameEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("太空篇的胜利目标")).font(.headline).glassText()
            AnyView(SpaceGoalMeters(e: e))
            Text(LS("失败条件和地球上一样：全球联合执法到 100%、资金连续 30 天为负，或总部所在国警觉到顶。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: GameColor.sky)
    }
}

/// 游戏主画面顶上的太空横幅
struct SpaceBanner: View {
    let e: GameEngine
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "airplane.departure").font(.caption.weight(.bold)).glassText(GameColor.sky)
                Text(LS("前哨 {0}/{1}", e.spaceGoalOutposts.count, e.spaceWinColonies)).font(.caption.weight(.bold)).monospacedDigit().glassText()
                Text(LS("营收 {0}", Money.format(e.space?.revenue ?? 0))).font(.caption.weight(.semibold)).monospacedDigit().glassText(GameColor.sky)
                Spacer(minLength: 4)
                Text(LS("在天上 {0}", e.flightsInAir)).font(.caption2).glassText(.white.opacity(0.75))
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: GameColor.sky, interactive: true)
    }
}

// MARK: 星图

struct SpaceMapPane: View {
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        VStack(spacing: 12) {
            AnyView(SolarSystemCard(e: e, d: d))
            if d.corona != nil {
                NavigationLink(value: "corona") { CoronaRow(e: e) }
                    .buttonStyle(GlassPressStyle())
            }
            ForEach(d.bodies) { b in
                NavigationLink(value: b.id) { SpaceBodyRow(e: e, d: d, b: b) }
                    .buttonStyle(GlassPressStyle())
            }
        }
    }
}

struct SolarSystemCard: View {
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SolarSystemCanvas(e: e, d: d).frame(height: 300)
            Text(LS("示意图，不按比例。亮圈表示发射窗口开着，虚线是在天上的货船。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .padding(12).frame(maxWidth: .infinity).gamePanel(22)
    }
}

/// 太阳系示意图：轨道、星球、发射窗口、在天上的货船
struct SolarSystemCanvas: View {
    let e: GameEngine
    let d: SpaceDef

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxR = min(size.width, size.height) / 2 - 18
            let earthR = radius(1, maxR)
            let day: Double = e.state.day

            // 太阳
            let sunRect = CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)
            ctx.fill(Path(ellipseIn: sunRect.insetBy(dx: -10, dy: -10)), with: .radialGradient(Gradient(colors: [Color.yellow.opacity(0.45), .clear]), center: center, startRadius: 4, endRadius: 26))
            ctx.fill(Path(ellipseIn: sunRect), with: .color(Color(red: 1, green: 0.85, blue: 0.4)))
            // 1.17：建了近日轨道站以后，太阳上画出日冕族住的磁场环
            if e.hasStation {
                for k in 0..<6 {
                    let a0 = Double(k) / 6 * 2 * Double.pi + day / 40
                    var loop = Path()
                    loop.addArc(center: CGPoint(x: center.x + 15 * CGFloat(cos(a0)), y: center.y + 15 * CGFloat(sin(a0))), radius: 8,
                                startAngle: .radians(a0 - Double.pi / 2), endAngle: .radians(a0 + Double.pi / 2), clockwise: false)
                    ctx.stroke(loop, with: .color(Color(red: 1, green: 0.6, blue: 0.25).opacity(0.75)), lineWidth: 1.4)
                }
            }

            // 轨道
            for b in d.bodies where b.orbit > 0 {
                let r = radius(b.orbit, maxR)
                let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                ctx.stroke(ring, with: .color(.white.opacity(b.id == "belt" ? 0.1 : 0.16)), style: StrokeStyle(lineWidth: b.id == "belt" ? 7 : 0.8))
            }
            ctx.stroke(Path(ellipseIn: CGRect(x: center.x - earthR, y: center.y - earthR, width: earthR * 2, height: earthR * 2)), with: .color(.white.opacity(0.2)), lineWidth: 0.8)

            let earth = position(center, earthR, day / 365 * 2 * Double.pi + 0.4)
            func spot(_ b: SpaceBodyDef) -> CGPoint {
                let angle: Double = day / b.period * 2 * Double.pi
                if b.orbit <= 0 { return CGPoint(x: earth.x + 16 * CGFloat(cos(angle)), y: earth.y + 16 * CGFloat(sin(angle))) }
                return position(center, radius(b.orbit, maxR), angle + Double(b.travelDays) / 9)
            }

            // 货船
            for f in e.space?.flights ?? [] {
                guard let c = d.colony(f.colony), let b = d.body(c.body) else { continue }
                let p = spot(b)
                let (from, to) = f.outbound ? (earth, p) : (p, earth)
                var line = Path()
                line.move(to: from); line.addLine(to: to)
                ctx.stroke(line, with: .color(GameColor.sky.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                let t = CGFloat(max(0, min(1, (day - f.departDay) / max(1, f.arriveDay - f.departDay))))
                let ship = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
                ctx.fill(Path(ellipseIn: CGRect(x: ship.x - 3, y: ship.y - 3, width: 6, height: 6)), with: .color(f.smuggle ? GameColor.amber : GameColor.sky))
            }

            // 地球
            ctx.fill(Path(ellipseIn: CGRect(x: earth.x - 7, y: earth.y - 7, width: 14, height: 14)), with: .color(Color(red: 0.3, green: 0.6, blue: 1)))
            ctx.draw(Text(LS("地球")).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: earth.x, y: earth.y + 15))

            // 星球
            for b in d.bodies {
                let p = spot(b)
                let r: CGFloat = b.orbit <= 0 ? 4 : (b.id == "belt" ? 5 : (b.orbit < 0.5 ? 6 : 8))
                if e.windowOpen(b) && b.windowEvery != nil {
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - r - 5, y: p.y - r - 5, width: (r + 5) * 2, height: (r + 5) * 2)), with: .color(GameColor.mint.opacity(0.8)), lineWidth: 1.5)
                }
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(SpaceColor.body(b)))
                if b.orbit > 0 {
                    // 离太阳很近的星球（水星）把名字写在上方，免得和金星的名字挤在一起
                    let ly = b.orbit < 0.5 ? p.y - r - 9 : p.y + r + 9
                    ctx.draw(Text(LD(b.name)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: p.x, y: ly))
                }
            }
        }
    }

    private func radius(_ orbit: Double, _ maxR: CGFloat) -> CGFloat { CGFloat(sqrt(orbit / 2.77)) * maxR }
    private func position(_ c: CGPoint, _ r: CGFloat, _ angle: Double) -> CGPoint {
        CGPoint(x: c.x + r * CGFloat(cos(angle)), y: c.y + r * CGFloat(sin(angle)))
    }
}

struct SpaceWindowPill: View {
    let e: GameEngine
    let b: SpaceBodyDef
    var body: some View {
        if b.windowEvery == nil {
            Pill(text: LS("随时能飞"), symbol: "checkmark.circle.fill", color: GameColor.mint)
        } else if e.windowOpen(b) {
            Pill(text: LS("窗口开着，还剩 {0} 天", e.windowLeft(b)), symbol: "circle.circle.fill", color: GameColor.mint)
        } else {
            Pill(text: LS("{0} 天后开窗", e.daysToWindow(b)), symbol: "clock.fill", color: GameColor.amber)
        }
    }
}

struct SpaceBodyRow: View {
    let e: GameEngine
    let d: SpaceDef
    let b: SpaceBodyDef
    var body: some View {
        let cols = d.colonies.filter { $0.body == b.id }
        let mine = cols.filter { e.outpost($0.id) != nil }.count
        return HStack(spacing: 12) {
            Circle().fill(SpaceColor.body(b)).frame(width: 34, height: 34)
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
                .shadow(color: SpaceColor.body(b).opacity(0.6), radius: 5)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(LD(b.name)).font(.headline).glassText()
                    Text(LS("单程 {0} 天", b.travelDays)).font(.caption2).glassText(.white.opacity(0.65))
                }
                SpaceWindowPill(e: e, b: b)
                Text(LS("{0} 座星城 · 你的前哨 {1}", cols.count, mine)).font(.caption2).glassText(.white.opacity(0.7))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.5))
        }
        .sheetCard()
    }
}

// MARK: 一颗星球

struct SpacePlanetPage: View {
    @ObservedObject var game: GameController
    let bodyID: String
    @State private var launching: String?

    var body: some View {
        ScrollView {
            if let e = game.engine, let d = e.spaceDef, let b = d.body(bodyID) {
                VStack(spacing: 12) {
                    AnyView(PlanetHeroCard(e: e, d: d, b: b))
                    ForEach(d.colonies.filter { $0.body == b.id }) { c in
                        ColonyCard(game: game, e: e, d: d, c: c, launch: { launching = $0 })
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .navigationTitle(LD(game.engine?.spaceDef?.body(bodyID)?.name ?? ""))
        .sheet(item: Binding(get: { launching.map { LaunchTarget(id: $0) } }, set: { launching = $0?.id })) { t in
            LaunchSheet(game: game, colony: t.id).presentationDetents([.large]).legacySheetGlass()
        }
    }
}

struct PlanetHeroCard: View {
    let e: GameEngine
    let d: SpaceDef
    let b: SpaceBodyDef
    var body: some View {
        let cols = d.colonies.filter { $0.body == b.id }
        let mine = Set(cols.filter { e.outpost($0.id) != nil }.map(\.id))
        return VStack(alignment: .leading, spacing: 10) {
            PlanetSceneView(planet: b, colonies: cols, outposts: mine).frame(height: 250)
            HStack(spacing: 6) {
                SpaceWindowPill(e: e, b: b)
                Pill(text: LS("单程 {0} 天", b.travelDays), symbol: "clock", color: .white)
                Pill(text: LS("地球货卖 ×{0}", String(format: "%.1f", b.markup)), symbol: "arrow.up.right", color: GameColor.amber)
            }
            if let n = e.spaceNation(on: b.id) { AnyView(SpaceNationPill(n: n)) }
            Text(LD(b.blurb)).font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            if b.slingshot == true {
                Text(LS("可以走引力弹弓：燃料少四成半，路上多花一半时间。")).font(.caption2).glassText(.white.opacity(0.6))
            }
        }
        .sheetCard(tint: SpaceColor.body(b))
    }
}

// MARK: 星城

struct SpaceColoniesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    let launch: (String) -> Void
    var body: some View {
        VStack(spacing: 12) {
            Text(LS("每座星城都有殖民管理局收税、轨道海关查走私、太空巡逻舰拦船。建了前哨，税少收两成，还能攒太空资源运回地球。"))
                .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(d.colonies) { c in
                ColonyCard(game: game, e: e, d: d, c: c, launch: launch)
            }
        }
    }
}

struct ColonyCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    let c: ColonyDef
    let launch: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            AnyView(ColonyTitle(e: e, d: d, c: c))
            AnyView(ColonyRisk(e: e, c: c))
            AnyView(ColonyTrade(e: e, d: d, c: c))
            AnyView(OutpostBox(game: game, e: e, d: d, c: c, launch: launch))
        }
        .sheetCard(tint: e.outpost(c.id) != nil ? GameColor.mint : nil)
    }
}

struct ColonyTitle: View {
    let e: GameEngine
    let d: SpaceDef
    let c: ColonyDef
    var body: some View {
        let b = d.body(c.body)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Circle().fill(b.map(SpaceColor.body) ?? .white).frame(width: 10, height: 10)
                Text(LD(c.name)).font(.headline).glassText()
                Text(LD(b?.name ?? "")).font(.caption2).glassText(.white.opacity(0.6))
                Spacer(minLength: 0)
                if e.space?.alien?.colony == c.id { Pill(text: LS("外星商船"), symbol: "sparkles", color: GameColor.purple) }
            }
            Text(LD(c.blurb)).font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ColonyRisk: View {
    let e: GameEngine
    let c: ColonyDef
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(LS("{0} · 税 {1}%", LD(c.authority), Int((e.effectiveTax(c) * 100).rounded()))).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.8))
            BaseBar(label: LS("海关"), value: c.customs, color: GameColor.amber)
            BaseBar(label: LS("巡逻"), value: c.patrol, color: GameColor.sky)
            BaseBar(label: LS("热度"), value: e.heat(c.id) / 100, color: SpaceColor.heat(e.heat(c.id)))
        }
    }
}

struct ColonyTrade: View {
    let e: GameEngine
    let d: SpaceDef
    let c: ColonyDef
    var body: some View {
        let wants = c.demand.sorted { $0.value > $1.value }.map { LS("{0} ×{1}", LD(e.cfg.good($0.key)?.name ?? $0.key), String(format: "%.2f", $0.value)) }
        let r = d.resource(c.resource)
        return VStack(alignment: .leading, spacing: 4) {
            Text(LS("想要：{0}", wants.joined(separator: LS("、")))).font(.caption2).glassText(GameColor.amber)
            Text(LS("出产：{0}（运回地球一舱 {1}）", LD(r?.name ?? c.resource), Money.format(r?.price ?? 0))).font(.caption2).glassText(GameColor.mint)
        }
    }
}

struct OutpostBox: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    let c: ColonyDef
    let launch: (String) -> Void
    /// 1.16：打开星城之间直达的运单
    @State private var interFrom: String?

    private func inter(_ id: String) { interFrom = id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let o = e.outpost(c.id) {
                AnyView(status(o))
            }
            AnyView(buttons)
        }
        .sheet(item: Binding(get: { interFrom.map { LaunchTarget(id: $0) } }, set: { interFrom = $0?.id })) { t in
            AnyView(InterShipSheet(game: game, from: t.id)).presentationDetents([.medium, .large]).legacySheetGlass()
        }
    }

    private func status(_ o: Outpost) -> some View {
        let cap = d.stockPerLevel * Double(o.level)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(LS("前哨 {0} 级", o.level)).font(.caption.weight(.bold)).glassText(GameColor.mint)
                if let u = o.closedUntil { Pill(text: LS("关停到第 {0} 天", u), symbol: "lock.fill", color: GameColor.coral) }
            }
            BaseBar(label: LS("存货"), value: o.stock / max(1, cap), color: GameColor.mint, trailing: "\(Int(o.stock))/\(Int(cap))")
        }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            SpaceActionButton(title: LS("发货"), symbol: "airplane.departure", tint: GameColor.sky) { launch(c.id) }
            if let o = e.outpost(c.id) {
                if o.level < d.maxOutpostLevel {
                    SpaceActionButton(title: LS("升级 {0}", Money.format(e.outpostUpgradeCost(c, o))), symbol: "arrow.up.circle.fill", tint: GameColor.amber) {
                        run(e.canUpgradeOutpost(c.id)) { _ = $0.upgradeOutpost(c.id) }
                    }
                }
                SpaceActionButton(title: LS("运回 {0} 舱", e.homePods(c.id)), symbol: "arrow.down.to.line", tint: GameColor.mint) {
                    run(e.canShipHome(c.id)) { _ = $0.shipHome(c.id) }
                }
                if e.statesDef != nil && !e.interDestinations(from: c.id).isEmpty {
                    SpaceActionButton(title: LS("直达"), symbol: "arrow.triangle.swap", tint: GameColor.purple) { inter(c.id) }
                }
            } else {
                SpaceActionButton(title: LS("建前哨 {0}", Money.format(c.outpostCost)), symbol: "plus.circle.fill", tint: GameColor.mint) {
                    run(e.canBuildOutpost(c.id)) { _ = $0.buildOutpost(c.id) }
                }
            }
        }
    }

    private func run(_ reason: String?, _ f: @escaping (inout GameEngine) -> Void) {
        if let reason { game.showToast(reason); return }
        game.act(f)
    }
}

struct SpaceActionButton: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                .glassText(tint).frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: tint, interactive: true)
    }
}

// MARK: 航班

struct SpaceFlightsPane: View {
    let e: GameEngine
    let d: SpaceDef
    let launch: () -> Void
    var body: some View {
        let flights = (e.space?.flights ?? []).sorted { $0.arriveDay < $1.arriveDay }
        return VStack(spacing: 12) {
            SpaceActionButton(title: LS("发射一班（{0}/{1} 在天上）", e.flightsInAir, e.flightSlots), symbol: "airplane.departure", tint: GameColor.sky, action: launch)
            if flights.isEmpty {
                Text(LS("天上还没有货船。挑一座星城，把它想要的地球货送过去。")).font(.footnote).glassText(.white.opacity(0.7)).sheetCard()
            }
            ForEach(flights) { f in FlightRow(e: e, d: d, f: f) }
            AnyView(SpaceStatsCard(e: e))
        }
    }
}

struct FlightRow: View {
    let e: GameEngine
    let d: SpaceDef
    let f: SpaceFlight
    var body: some View {
        let c = d.colony(f.colony)
        let cargo = f.outbound && f.from == nil ? LD(e.cfg.good(f.good)?.name ?? f.good) : LD(d.resource(f.good)?.name ?? f.good)
        let route = f.from.map { LS("{0} → {1}", LD(d.colony($0)?.name ?? ""), LD(c?.name ?? "")) }
            ?? (f.outbound ? LS("地球 → {0}", LD(c?.name ?? "")) : LS("{0} → 地球", LD(c?.name ?? "")))
        let t = max(0, min(1, (e.state.day - f.departDay) / max(1, f.arriveDay - f.departDay)))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: f.outbound ? "airplane.departure" : "airplane.arrival").font(.caption.weight(.bold)).glassText(f.smuggle ? GameColor.amber : GameColor.sky)
                Text(route).font(.subheadline.weight(.semibold)).glassText()
                Spacer(minLength: 0)
                Text(LS("还有 {0} 天", max(0, Int((f.arriveDay - e.state.day).rounded(.up))))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.75))
            }
            GlassMeter(value: t, color: f.smuggle ? GameColor.amber : GameColor.sky, height: 6)
            HStack(spacing: 6) {
                Pill(text: LS("{0} 舱{1}", f.pods, cargo), symbol: "shippingbox.fill", color: .white)
                if f.smuggle { Pill(text: LS("走私"), symbol: "eye.slash.fill", color: GameColor.amber) }
                if f.escort { Pill(text: LS("护航"), symbol: "shield.fill", color: GameColor.sky) }
                if f.slingshot { Pill(text: LS("引力弹弓"), symbol: "arrow.triangle.capsulepath", color: GameColor.purple) }
            }
        }
        .sheetCard()
    }
}

struct SpaceStatsCard: View {
    let e: GameEngine
    var body: some View {
        let s = e.space
        return HStack(spacing: 8) {
            Pill(text: LS("到港 {0}", s?.landed ?? 0), symbol: "checkmark.seal.fill", color: GameColor.mint)
            Pill(text: LS("被扣 {0}", s?.seized ?? 0), symbol: "xmark.seal.fill", color: GameColor.coral)
            Pill(text: LS("燃料价 ×{0}", String(format: "%.2f", s?.fuelPrice ?? 1)), symbol: "fuelpump.fill", color: GameColor.amber)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: 发射场

struct SpacePadPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        VStack(spacing: 12) {
            AnyView(PadCard(game: game, e: e, d: d))
            if e.space?.alien != nil { AnyView(AlienCard(game: game, e: e, d: d)) }
            AnyView(BoonsCard(e: e, d: d))
            AnyView(SpaceLogCard(e: e))
        }
    }
}

struct PadCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        let lv = e.space?.padLevel ?? 1
        let p = d.pad(lv)
        return VStack(alignment: .leading, spacing: 9) {
            PaneHeader(title: e.launchSiteName, symbol: "flame.fill", color: GameColor.amber, trailing: LS("{0} 级", lv))
            HStack(spacing: 6) {
                Pill(text: LS("一班 {0} 舱", e.podCapacity), symbol: "shippingbox.fill", color: .white)
                Pill(text: LS("同时 {0} 班", p.flights), symbol: "airplane", color: GameColor.sky)
            }
            HStack(spacing: 6) {
                Pill(text: LS("燃料 −{0}%", Int(p.fuelDiscount * 100)), symbol: "fuelpump.fill", color: GameColor.amber)
                Pill(text: LS("轨道防卫站 −{0}%", Int(p.defense * 100)), symbol: "shield.lefthalf.filled", color: GameColor.mint)
            }
            if lv < d.pads.count {
                let next = d.pad(lv + 1)
                SpaceActionButton(title: LS("升到 {0} 级 · {1}", lv + 1, Money.format(next.cost)), symbol: "arrow.up.circle.fill", tint: GameColor.amber) {
                    if let r = e.canUpgradePad() { game.showToast(r) } else { game.act { _ = $0.upgradePad() } }
                }
            }
            Text(LS("轨道防卫站减少被拦的机会；护航的太空巡逻舰另外按班付钱。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: GameColor.amber)
    }
}

struct AlienCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        let a = e.space?.alien
        let stock = e.alienStock()
        let boon = a?.boon.flatMap { d.boon($0) }
        return VStack(alignment: .leading, spacing: 9) {
            PaneHeader(title: LS("外星商船"), symbol: "sparkles", color: GameColor.purple, trailing: LS("停到第 {0} 天", a?.until ?? 0))
            Text(LS("停在{0}附近。它会按 {1} 倍的价钱收下同一颗星球上所有前哨的存货。", LD(d.colony(a?.colony ?? "")?.name ?? ""), String(format: "%.1f", d.alienBuyMult)))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            if a?.traded != true && stock.pods >= 1 {
                SpaceActionButton(title: LS("卖 {0} 舱 · {1}", Int(stock.pods), Money.format(stock.value)), symbol: "arrow.left.arrow.right", tint: GameColor.purple) {
                    game.act { $0.sellToAlien() }
                }
            }
            if let b = boon, e.space?.boons.contains(b.id) != true {
                Text(LS("还带来了「{0}」：{1}", LD(b.name), LD(b.text))).font(.caption).glassText(GameColor.purple)
                SpaceActionButton(title: LS("买下 · {0}", Money.format(b.cost)), symbol: "cart.fill", tint: GameColor.purple) {
                    if let r = e.canBuyBoon() { game.showToast(r) } else { game.act { $0.buyBoon() } }
                }
            }
        }
        .sheetCard(tint: GameColor.purple)
    }
}

struct BoonsCard: View {
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        let owned = (e.space?.boons ?? []).compactMap { d.boon($0) }
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("外星科技"), symbol: "atom", color: GameColor.purple, trailing: "\(owned.count) / \(d.boons.count)")
            if owned.isEmpty {
                Text(LS("外星商船偶尔会带来科技，可以向它买。")).font(.caption).glassText(.white.opacity(0.7))
            }
            ForEach(owned) { b in
                Text(LS("「{0}」：{1}", LD(b.name), LD(b.text))).font(.caption).glassText(.white.opacity(0.85))
            }
        }
        .sheetCard()
    }
}

struct SpaceLogCard: View {
    let e: GameEngine
    var body: some View {
        let log = e.space?.log ?? []
        return VStack(alignment: .leading, spacing: 5) {
            PaneHeader(title: LS("太空日志"), symbol: "list.bullet.rectangle", color: .white)
            if log.isEmpty { Text(LS("还没有记录")).font(.caption).glassText(.white.opacity(0.6)) }
            ForEach(Array(log.prefix(12).enumerated()), id: \.offset) { _, line in
                Text(LD(line)).font(.caption2).glassText(.white.opacity(0.8))
            }
        }
        .sheetCard()
    }
}

// MARK: 发射一班

struct LaunchSheet: View {
    @ObservedObject var game: GameController
    @State private var colony: String
    @State private var good = ""
    @State private var pods = 4
    @State private var smuggle = false
    @State private var escort = false
    @State private var slingshot = false
    @Environment(\.dismiss) private var dismiss

    init(game: GameController, colony: String?) {
        self.game = game
        _colony = State(initialValue: colony ?? game.engine?.spaceDef?.colonies.first?.id ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let e = game.engine, let d = e.spaceDef {
                    VStack(spacing: 12) {
                        AnyView(LaunchColonyPicker(e: e, d: d, colony: $colony))
                        AnyView(LaunchGoodPicker(e: e, d: d, colony: colony, good: $good))
                        AnyView(LaunchOptions(e: e, d: d, colony: colony, pods: $pods, smuggle: $smuggle, escort: $escort, slingshot: $slingshot))
                        AnyView(LaunchQuoteCard(e: e, d: d, colony: colony, good: pickedGood(e, d), pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot))
                        AnyView(launchButton(e, d))
                    }
                    .padding(16)
                }
            }
            .navigationTitle(LS("发射一班"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { pods = min(pods, game.engine?.podCapacity ?? 4) }
        }
    }

    /// 没选的时候，自动挑这座星城最想要、而且已经解锁的地球货
    private func pickedGood(_ e: GameEngine, _ d: SpaceDef) -> String {
        if !good.isEmpty && e.state.unlockedGoods.contains(good) { return good }
        let c = d.colony(colony)
        let best = c?.demand.filter { e.state.unlockedGoods.contains($0.key) }.max { $0.value < $1.value }?.key
        return best ?? e.cfg.playableGoods.first { e.state.unlockedGoods.contains($0.id) }?.id ?? "electronics"
    }

    private func launchButton(_ e: GameEngine, _ d: SpaceDef) -> some View {
        let g = pickedGood(e, d)
        let reason = e.canLaunch(colony: colony, good: g, pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot)
        return VStack(spacing: 6) {
            Button {
                if let reason { game.showToast(reason); return }
                let (c, p, s, es, sl) = (colony, pods, smuggle, escort, slingshot)
                game.act { _ = $0.launch(colony: c, good: g, pods: p, smuggle: s, escort: es, slingshot: sl) }
                dismiss()
            } label: {
                Text(LS("点火发射")).font(.headline).glassText()
                    .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: reason == nil ? GameColor.mint : nil, interactive: true)
            if let reason { Text(LD(reason)).font(.caption).glassText(GameColor.amber) }
        }
    }
}

struct LaunchColonyPicker: View {
    let e: GameEngine
    let d: SpaceDef
    @Binding var colony: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("目的地")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(d.colonies) { c in
                    LaunchColonyChip(e: e, d: d, c: c, on: colony == c.id) { colony = c.id }
                }
            }
        }
        .sheetCard()
    }
}

struct LaunchColonyChip: View {
    let e: GameEngine
    let d: SpaceDef
    let c: ColonyDef
    let on: Bool
    let action: () -> Void
    var body: some View {
        let b = d.body(c.body)
        let open = b.map { e.windowOpen($0) } ?? true
        return Button(action: action) {
            VStack(spacing: 2) {
                Text(LD(c.name)).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(LD(open ? LD(b?.name ?? "") : LS("{0} · {1} 天后开窗", LD(b?.name ?? ""), b.map { e.daysToWindow($0) } ?? 0))).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .glassText(on ? GameColor.sky : .white.opacity(open ? 1 : 0.5))
            .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.sky : nil, interactive: true)
    }
}

struct LaunchGoodPicker: View {
    let e: GameEngine
    let d: SpaceDef
    let colony: String
    @Binding var good: String
    var body: some View {
        let c = d.colony(colony)
        let goods = e.cfg.playableGoods.filter { e.state.unlockedGoods.contains($0.id) && $0.id != "contraband" }
            .sorted { (c?.demand[$0.id] ?? 1) > (c?.demand[$1.id] ?? 1) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("货物（星城想要的排在前面）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(goods) { g in
                    LaunchGoodChip(name: LD(g.name), mult: c?.demand[g.id], on: good == g.id) { good = g.id }
                }
            }
        }
        .sheetCard()
    }
}

struct LaunchGoodChip: View {
    let name: String
    let mult: Double?
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                if let mult { Text("×\(String(format: "%.2f", mult))").font(.caption2.weight(.bold)).glassText(GameColor.amber) }
            }
            .glassText(on ? GameColor.sky : .white)
            .frame(maxWidth: .infinity).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.sky : nil, interactive: true)
    }
}

struct LaunchOptions: View {
    let e: GameEngine
    let d: SpaceDef
    let colony: String
    @Binding var pods: Int
    @Binding var smuggle: Bool
    @Binding var escort: Bool
    @Binding var slingshot: Bool
    var body: some View {
        let b = d.colony(colony).flatMap { d.body($0.body) }
        return VStack(alignment: .leading, spacing: 10) {
            Stepper(value: $pods, in: 1...max(1, e.podCapacity)) {
                Text(LS("货舱：{0} / {1}", pods, e.podCapacity)).font(.subheadline.weight(.semibold)).glassText()
            }
            Toggle(isOn: $smuggle) { LaunchToggleLabel(title: LS("走私"), note: LS("不交税，黑市多卖一成半，但可能被轨道海关拦下")) }
            Toggle(isOn: $escort) { LaunchToggleLabel(title: LS("太空巡逻舰护航"), note: LS("被拦的机会减半，硬闯也更有把握")) }
            if b?.slingshot == true {
                Toggle(isOn: $slingshot) { LaunchToggleLabel(title: LS("引力弹弓"), note: LS("燃料少四成半，路上多花一半时间")) }
            }
        }
        .tint(GameColor.mint)
        .sheetCard()
    }
}

struct LaunchToggleLabel: View {
    let title: String
    let note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.subheadline.weight(.semibold)).glassText()
            Text(note).font(.caption2).glassText(.white.opacity(0.65))
        }
    }
}

struct LaunchQuoteCard: View {
    let e: GameEngine
    let d: SpaceDef
    let colony: String
    let good: String
    let pods: Int
    let smuggle: Bool
    let escort: Bool
    let slingshot: Bool
    var body: some View {
        let q = e.quote(colony: colony, good: good, pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot)
        let risk = d.colony(colony).map { e.interceptChance($0, escort: escort) } ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("这一班"), symbol: "doc.text.fill", color: GameColor.sky, trailing: LS("{0} 天到", q?.days ?? 0))
            QuoteLine(label: LS("进货"), value: -(q?.buy ?? 0))
            QuoteLine(label: LS("燃料"), value: -(q?.fuel ?? 0))
            if escort { QuoteLine(label: LS("护航"), value: -(q?.escort ?? 0)) }
            QuoteLine(label: LS("到港卖价"), value: q?.sale ?? 0)
            if !smuggle { QuoteLine(label: LS("殖民管理局的税"), value: -(q?.tax ?? 0)) }
            GlassDivider()
            QuoteLine(label: LS("一路平安能赚"), value: q?.net ?? 0, bold: true)
            if smuggle {
                Text(LS("被轨道海关拦下的机会约 {0}%", Int((risk * 100).rounded()))).font(.caption).glassText(SpaceColor.heat(risk * 150))
            }
        }
        .sheetCard(tint: GameColor.sky)
    }
}

struct QuoteLine: View {
    let label: String
    let value: Double
    var bold = false
    var body: some View {
        HStack {
            Text(label).font(bold ? .subheadline.weight(.bold) : .caption).glassText(.white.opacity(bold ? 1 : 0.75))
            Spacer()
            Text(Money.format(value)).font(bold ? .subheadline.weight(.bold) : .caption.weight(.semibold)).monospacedDigit()
                .glassText(value >= 0 ? GameColor.mint : GameColor.coral)
        }
    }
}

/// 游戏画面底部的火箭按钮
struct SpaceRocketButton: View {
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            Image(systemName: "airplane.departure").font(.subheadline.weight(.bold)).glassText(GameColor.sky)
                .frame(width: 50, height: 50).contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(Circle(), tint: GameColor.sky, interactive: true)
    }
}

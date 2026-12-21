import SwiftUI

// MARK: - 1.15 多重宇宙篇的界面
// 每一块都是单独的小 View，body 里不嵌太深（1.13.1 的闪退就是视图类型套得太深）。

enum RiftTab: String, CaseIterable, Identifiable {
    case worlds, runs, echoes, chrono
    var id: String { rawValue }
    var title: String {
        switch self {
        case .worlds: return LS("世界")
        case .runs: return LS("货运")
        case .echoes: return LS("回响")
        case .chrono: return LS("时序")
        }
    }
    var symbol: String {
        switch self {
        case .worlds: return "globe.europe.africa.fill"
        case .runs: return "shippingbox.fill"
        case .echoes: return "waveform.path"
        case .chrono: return "hourglass"
        }
    }
}

enum RiftColor {
    static let main = GameColor.purple
    static func world(_ w: RiftWorldDef) -> Color { Color(red: w.tint[0], green: w.tint[1], blue: w.tint[2]) }
    static func heat(_ v: Double) -> Color { v >= 70 ? GameColor.coral : v >= 40 ? GameColor.amber : GameColor.mint }
}

struct RiftTarget: Identifiable { let id: String }

// MARK: 面板

struct RiftSheet: View {
    @ObservedObject var game: GameController
    @State var tab: RiftTab
    @State private var sending: String?
    @State private var path: [String]
    /// 截图用：打开时直接进到某个世界、或者直接弹出派货单
    static var demoWorld: String?
    static var demoSend: String?

    init(game: GameController, tab: RiftTab) {
        self.game = game
        _tab = State(initialValue: tab)
        _path = State(initialValue: Self.demoWorld.map { [$0] } ?? [])
        _sending = State(initialValue: Self.demoSend)
    }

    var body: some View {
        NavigationStack(path: $path) {
            AnyView(page)
        }
    }

    /// 拆开来写，免得整个面板的视图类型套得太深
    private var page: some View {
        AnyView(scroll)
            .navigationTitle(LS("多重宇宙"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in RiftWorldPage(game: game, worldID: id, send: { sending = $0 }) }
            .sheet(item: Binding(get: { sending.map { RiftTarget(id: $0) } }, set: { sending = $0?.id })) { t in
                AnyView(RiftSendSheet(game: game, start: t.id))
                    .presentationDetents([.large])
                    .legacySheetGlass()
            }
    }

    private var scroll: some View {
        ScrollView {
            if let e = game.engine, e.isRiftGame, let d = e.riftDef {
                AnyView(VStack(spacing: 12) {
                    AnyView(RiftHeaderCard(e: e))
                    AnyView(RiftTabBar(tab: $tab))
                    AnyView(content(e, d))
                }
                .padding(.horizontal, 16).padding(.bottom, 30))
            } else {
                AnyView(Text(LS("这局不是多重宇宙篇")).font(.headline).glassText().padding(.top, 60))
            }
        }
    }

    private func content(_ e: GameEngine, _ d: RiftDef) -> AnyView {
        switch tab {
        case .worlds: return AnyView(RiftWorldsPane(e: e, d: d))
        case .runs: return AnyView(RiftRunsPane(e: e, d: d, send: { sending = "" }))
        case .echoes: return AnyView(RiftEchoesPane(game: game, e: e, d: d))
        case .chrono: return AnyView(RiftChronoPane(e: e, d: d))
        }
    }
}

struct RiftTabBar: View {
    @Binding var tab: RiftTab
    var body: some View {
        HStack(spacing: 6) {
            ForEach(RiftTab.allCases) { t in
                Button { tab = t } label: {
                    Label(t.title, systemImage: t.symbol).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .glassText(tab == t ? RiftColor.main : .white.opacity(0.8))
                        .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: tab == t ? RiftColor.main : nil, interactive: true)
            }
        }
    }
}

struct RiftHeaderCard: View {
    let e: GameEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "hourglass").font(.title2).glassText(RiftColor.main)
                    .frame(width: 52, height: 52).gameGlass(Circle(), tint: RiftColor.main)
                VStack(alignment: .leading, spacing: 3) {
                    Text(LS("多重宇宙篇")).font(.title2.bold()).glassText()
                    Text(LS("裂隙站 · {0}", LD(e.name(e.state.hq)))).font(.footnote).glassText(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
            }
            AnyView(RiftGoalMeters(e: e))
        }
        .sheetCard(tint: RiftColor.main)
    }
}

struct RiftGoalMeters: View {
    let e: GameEngine
    var body: some View {
        let worlds = e.riftGoalWorlds
        let rev = e.rift?.revenue ?? 0
        let paradox = e.rift?.paradox ?? 0
        let label = e.riftWinLevel > 1 ? LS("锚点到 {0} 级的世界", e.riftWinLevel) : LS("有锚点的世界")
        return VStack(alignment: .leading, spacing: 6) {
            HStack { Text(label).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(worlds) / \(e.riftWorldCount)").font(.caption.bold()).monospacedDigit().glassText(GameColor.mint) }
            GlassMeter(value: Double(worlds) / Double(max(1, e.riftWorldCount)), color: GameColor.mint)
            HStack { Text(LS("裂隙营收")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(Money.format(rev)) / \(Money.format(e.riftRevenueTarget))").font(.caption.bold()).monospacedDigit().glassText(RiftColor.main) }
            GlassMeter(value: rev / max(1, e.riftRevenueTarget), color: RiftColor.main)
            HStack { Text(LS("悖论值（不能到 100）")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(Int(paradox))").font(.caption.bold()).monospacedDigit().glassText(RiftColor.heat(paradox)) }
            GlassMeter(value: paradox / 100, color: RiftColor.heat(paradox))
        }
    }
}

/// 世界面板里的胜利目标（多重宇宙篇换成这张）
struct RiftGoalCard: View {
    let e: GameEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("多重宇宙篇的胜利目标")).font(.headline).glassText()
            AnyView(RiftGoalMeters(e: e))
            Text(LS("失败条件和地球上一样：全球联合执法到 100%、资金连续 30 天为负，或总部所在国警觉到顶。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: RiftColor.main)
    }
}

/// 游戏主画面顶上的多重宇宙横幅
struct RiftBanner: View {
    let e: GameEngine
    let open: () -> Void
    var body: some View {
        let paradox = e.rift?.paradox ?? 0
        return Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "hourglass").font(.caption.weight(.bold)).glassText(RiftColor.main)
                Text(LS("世界 {0}/{1}", e.riftGoalWorlds, e.riftWorldCount)).font(.caption.weight(.bold)).monospacedDigit().glassText()
                Text(LS("营收 {0}", Money.format(e.rift?.revenue ?? 0))).font(.caption.weight(.semibold)).monospacedDigit().glassText(RiftColor.main)
                Spacer(minLength: 4)
                Text(LS("悖论 {0}", Int(paradox))).font(.caption2.weight(.semibold)).monospacedDigit().glassText(RiftColor.heat(paradox))
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: RiftColor.main, interactive: true)
    }
}

/// 游戏画面底部的裂隙按钮
struct RiftButton: View {
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            Image(systemName: "hourglass").font(.subheadline.weight(.bold)).glassText(RiftColor.main)
                .frame(width: 50, height: 50).contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(Circle(), tint: RiftColor.main, interactive: true)
    }
}

// MARK: 世界

struct RiftWorldsPane: View {
    let e: GameEngine
    let d: RiftDef
    var body: some View {
        VStack(spacing: 12) {
            Text(LS("每个世界先付一次勘察费、建一个锚点安全屋，才能在那里派货。三个世界都要有够级别的锚点才算赢。"))
                .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(d.worlds) { w in
                NavigationLink(value: w.id) { RiftWorldRow(e: e, w: w) }
                    .buttonStyle(GlassPressStyle())
            }
        }
    }
}

struct RiftWorldRow: View {
    let e: GameEngine
    let w: RiftWorldDef
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RiftEraMap(e: e, w: w, compact: true).frame(height: 120).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            AnyView(RiftWorldTitle(e: e, w: w))
        }
        .sheetCard(tint: e.anchors(in: w.id).isEmpty ? nil : RiftColor.world(w))
    }
}

struct RiftWorldTitle: View {
    let e: GameEngine
    let w: RiftWorldDef
    var body: some View {
        let n = e.anchors(in: w.id).count
        let top = e.topLevel(w.id)
        let rev = e.rift?.worldRevenue[w.id] ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: w.symbol).font(.subheadline.weight(.bold)).glassText(RiftColor.world(w))
                Text(LD(w.name)).font(.headline).glassText()
                Text(LS("{0} 年", w.year)).font(.caption2).monospacedDigit().glassText(.white.opacity(0.6))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.5))
            }
            HStack(spacing: 6) {
                if n == 0 {
                    Pill(text: LS("还没去过 · 勘察费 {0}", Money.format(w.crossingCost)), symbol: "lock.open.fill", color: .white)
                } else {
                    Pill(text: LS("{0} 个锚点 · 最高 {1} 级", n, top), symbol: "mappin.and.ellipse", color: top >= e.riftWinLevel ? GameColor.mint : GameColor.amber)
                    Pill(text: LS("营收 {0}", Money.format(rev)), symbol: "banknote.fill", color: RiftColor.world(w))
                }
            }
        }
    }
}

/// 时代地图：苹果地图的底图换成离线贴图，按年代上色，上面画港口、锚点、航线和在路上的货
struct RiftEraMap: View {
    let e: GameEngine
    let w: RiftWorldDef
    var compact = false

    var body: some View {
        GeometryReader { geo in
            let box = RiftMapBox(w: w, size: geo.size)
            Color.black.opacity(0.3)
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay(alignment: .topLeading) { RiftMapImage(w: w, box: box) }
                .overlay(RiftColor.world(w).opacity(0.10))
                .overlay(RiftMapMarks(e: e, w: w, box: box, compact: compact))
                .clipped()
        }
    }
}

/// 时代地图的底图：离线地球贴图，按年代上色
struct RiftMapImage: View {
    let w: RiftWorldDef
    let box: RiftMapBox
    var body: some View {
        Image(uiImage: GlobeTextures.day()).resizable().interpolation(.medium)
            .frame(width: box.imageWidth, height: box.imageWidth / 2)
            .saturation(w.saturation)
            .colorMultiply(RiftColor.world(w))
            .offset(x: -box.x0, y: -box.y0)
    }
}

/// 地图的投影：把港口的经纬度换成画面上的点
struct RiftMapBox {
    let imageWidth: CGFloat
    let x0: CGFloat
    let y0: CGFloat

    init(w: RiftWorldDef, size: CGSize) {
        let lats = w.ports.map(\.lat), lons = w.ports.map(\.lon)
        let minLon = (lons.min() ?? -20), maxLon = (lons.max() ?? 20)
        let span = max(50, maxLon - minLon) * 1.25
        let midLon = (minLon + maxLon) / 2
        let midLat = ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2
        let width = max(1, size.width)
        imageWidth = width * 360 / CGFloat(span)
        x0 = CGFloat((midLon - span / 2 + 180) / 360) * imageWidth
        let cy = CGFloat((90 - midLat) / 180) * imageWidth / 2
        y0 = cy - size.height / 2
    }

    func point(_ lat: Double, _ lon: Double) -> CGPoint {
        CGPoint(x: CGFloat((lon + 180) / 360) * imageWidth - x0, y: CGFloat((90 - lat) / 180) * imageWidth / 2 - y0)
    }
}

struct RiftMapMarks: View {
    let e: GameEngine
    let w: RiftWorldDef
    let box: RiftMapBox
    let compact: Bool

    var body: some View {
        Canvas { ctx, _ in
            // 航线
            for lane in w.lanes ?? [] where lane.count == 2 {
                guard let a = w.port(lane[0]), let b = w.port(lane[1]) else { continue }
                var p = Path()
                p.move(to: box.point(a.lat, a.lon)); p.addLine(to: box.point(b.lat, b.lon))
                ctx.stroke(p, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
            }
            // 在路上的货
            for r in e.rift?.runs ?? [] where r.world == w.id && r.toWorld == w.id {
                guard let a = w.port(r.from), let b = w.port(r.to) else { continue }
                let pa = box.point(a.lat, a.lon), pb = box.point(b.lat, b.lon)
                var p = Path(); p.move(to: pa); p.addLine(to: pb)
                let c = r.smuggle ? GameColor.amber : GameColor.mint
                ctx.stroke(p, with: .color(c.opacity(0.8)), lineWidth: 1.6)
                let t = max(0, min(1, (e.state.day - r.departDay) / max(1, r.arriveDay - r.departDay)))
                let dot = CGPoint(x: pa.x + (pb.x - pa.x) * t, y: pa.y + (pb.y - pa.y) * t)
                ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)), with: .color(c))
            }
            // 港口和锚点
            for (i, port) in w.ports.enumerated() {
                let pt = box.point(port.lat, port.lon)
                if port.drowned == true {
                    let r = CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)
                    ctx.stroke(Path(ellipseIn: r), with: .color(GameColor.coral.opacity(0.8)), style: StrokeStyle(lineWidth: 1.2, dash: [2, 2]))
                } else if let a = e.anchor(w.id, port.id) {
                    let r = CGRect(x: pt.x - 7, y: pt.y - 7, width: 14, height: 14)
                    ctx.fill(Path(ellipseIn: r), with: .color(e.anchorOpen(a) ? GameColor.mint : GameColor.coral))
                    ctx.draw(Text("\(a.level)").font(.system(size: 9, weight: .heavy)).foregroundColor(.black), at: pt)
                } else {
                    let r = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
                    ctx.fill(Path(ellipseIn: r), with: .color(.white.opacity(0.9)))
                }
                if !compact {
                    // 港口挤在一起时，名字一上一下错开
                    ctx.draw(Text(port.name).font(.system(size: 10, weight: .semibold)).foregroundColor(.white),
                             at: CGPoint(x: pt.x, y: pt.y + (i % 2 == 0 ? 13 : -13)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct RiftWorldPage: View {
    @ObservedObject var game: GameController
    let worldID: String
    let send: (String) -> Void

    var body: some View {
        ScrollView {
            if let e = game.engine, let w = e.riftWorld(worldID) {
                VStack(spacing: 12) {
                    AnyView(RiftWorldHero(e: e, w: w))
                    AnyView(RiftGoodsCard(e: e, w: w))
                    ForEach(w.livePorts) { p in
                        RiftPortCard(game: game, e: e, w: w, p: p, send: send)
                    }
                    AnyView(RiftDrownedCard(w: w))
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .navigationTitle(LD(game.engine?.riftWorld(worldID)?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RiftWorldHero: View {
    let e: GameEngine
    let w: RiftWorldDef
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RiftEraMap(e: e, w: w).frame(height: 250).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(LS("{0} 年 · {1}", w.year, LD(w.agency))).font(.caption.weight(.semibold)).glassText(RiftColor.world(w))
            Text(LD(w.blurb)).font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            Text(LS("绿点是你的锚点，数字是等级；虚线是常走的航线，彩线是在路上的货。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: RiftColor.world(w))
    }
}

struct RiftGoodsCard: View {
    let e: GameEngine
    let w: RiftWorldDef
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("这个年代的货"), symbol: "shippingbox.fill", color: RiftColor.world(w))
            ForEach(w.goods) { g in RiftGoodLine(w: w, g: g) }
        }
        .sheetCard()
    }
}

struct RiftGoodLine: View {
    let w: RiftWorldDef
    let g: RiftGoodDef
    var body: some View {
        let best = g.sell.max { $0.value < $1.value }
        let src = g.from.compactMap { w.port($0)?.name }.joined(separator: LS("、"))
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: g.symbol).font(.caption).glassText(RiftColor.world(w))
                Text(LD(g.name)).font(.subheadline.weight(.semibold)).glassText()
                Spacer(minLength: 0)
                Text(LS("一箱 {0}", Money.format(g.price))).font(.caption2.weight(.semibold)).monospacedDigit().glassText(.white.opacity(0.75))
            }
            HStack(spacing: 6) {
                if g.contraband == true { Pill(text: LS("违禁品"), symbol: "eye.slash.fill", color: GameColor.amber) }
                if let em = g.embargo { Pill(text: em == "east" ? LS("东边禁运") : LS("西边禁运"), symbol: "nosign", color: GameColor.amber) }
                if g.future == true { Pill(text: LS("超前货 ×{0}", String(format: "%.1f", g.futureMult ?? 4)), symbol: "sparkles", color: RiftColor.main) }
            }
            Text(LS("产地：{0}", src)).font(.caption2).glassText(.white.opacity(0.65))
            if let best { Text(LS("最好卖：{0} ×{1}", w.port(best.key)?.name ?? best.key, String(format: "%.1f", best.value))).font(.caption2).glassText(GameColor.mint) }
        }
    }
}

struct RiftPortCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let w: RiftWorldDef
    let p: RiftPortDef
    let send: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AnyView(RiftPortTitle(e: e, w: w, p: p))
            AnyView(RiftPortRisk(p: p))
            AnyView(RiftAnchorBox(game: game, e: e, w: w, p: p, send: send))
        }
        .sheetCard(tint: e.anchor(w.id, p.id) != nil ? GameColor.mint : nil)
    }
}

struct RiftPortTitle: View {
    let e: GameEngine
    let w: RiftWorldDef
    let p: RiftPortDef
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(p.name).font(.headline).glassText()
                if let b = p.bloc { Text(b == "east" ? LS("东边") : b == "west" ? LS("西边") : LS("中立")).font(.caption2).glassText(.white.opacity(0.6)) }
                Spacer(minLength: 0)
                let made = w.goods.filter { $0.from.contains(p.id) }.map { LD($0.name) }
                if !made.isEmpty { Text(made.joined(separator: LS("、"))).font(.caption2).lineLimit(1).glassText(GameColor.amber) }
            }
            Text(LD(p.blurb)).font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct RiftPortRisk: View {
    let p: RiftPortDef
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            BaseBar(label: LS("海关"), value: p.customs, color: GameColor.amber)
            BaseBar(label: LS("税"), value: p.tax * 4, color: GameColor.sky, trailing: "\(Int((p.tax * 100).rounded()))%")
        }
    }
}

struct RiftAnchorBox: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let w: RiftWorldDef
    let p: RiftPortDef
    let send: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let a = e.anchor(w.id, p.id) { AnyView(status(a)) }
            AnyView(buttons)
        }
    }

    private func status(_ a: RiftAnchor) -> some View {
        HStack(spacing: 6) {
            Text(LS("锚点 {0} 级 · 一趟 {1} 箱", a.level, e.crateCapacity(w.id, p.id))).font(.caption.weight(.bold)).glassText(GameColor.mint)
            if let u = a.closedUntil, !e.anchorOpen(a) { Pill(text: LS("查封到第 {0} 天", u), symbol: "lock.fill", color: GameColor.coral) }
        }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if let a = e.anchor(w.id, p.id) {
                SpaceActionButton(title: LS("派货"), symbol: "shippingbox.fill", tint: RiftColor.main) { send("\(w.id).\(p.id)") }
                if a.level < (e.riftDef?.maxLevel ?? 3) {
                    SpaceActionButton(title: LS("升级 {0}", Money.format(e.anchorUpgradeCost(a))), symbol: "arrow.up.circle.fill", tint: GameColor.amber) {
                        run(e.canUpgradeAnchor(w.id, p.id)) { _ = $0.upgradeAnchor(w.id, p.id) }
                    }
                }
            } else {
                SpaceActionButton(title: LS("建锚点 {0}", Money.format(e.anchorBuildCost(w.id))), symbol: "plus.circle.fill", tint: GameColor.mint) {
                    run(e.canBuildAnchor(w.id, p.id)) { _ = $0.buildAnchor(w.id, p.id) }
                }
            }
        }
    }

    private func run(_ reason: String?, _ f: @escaping (inout GameEngine) -> Void) {
        if let reason { game.showToast(reason); return }
        game.act(f)
    }
}

struct RiftDrownedCard: View {
    let w: RiftWorldDef
    var body: some View {
        let gone = w.ports.filter { $0.drowned == true }
        return Group {
            if !gone.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    PaneHeader(title: LS("已经沉到海里的老港口"), symbol: "water.waves", color: GameColor.coral)
                    Text(gone.map(\.name).joined(separator: LS("、"))).font(.caption).glassText(.white.opacity(0.75))
                    Text(LS("地图上的红色虚线圈就是它们。")).font(.caption2).glassText(.white.opacity(0.6))
                }
                .sheetCard()
            }
        }
    }
}

// MARK: 货运

struct RiftRunsPane: View {
    let e: GameEngine
    let d: RiftDef
    let send: () -> Void
    var body: some View {
        let runs = (e.rift?.runs ?? []).sorted { $0.arriveDay < $1.arriveDay }
        return VStack(spacing: 12) {
            SpaceActionButton(title: LS("派一趟货"), symbol: "shippingbox.fill", tint: RiftColor.main, action: send)
            if runs.isEmpty {
                Text(LS("路上还没有货。先去一个世界建锚点，再从锚点派货。")).font(.footnote).glassText(.white.opacity(0.7)).sheetCard()
            }
            ForEach(runs) { r in RiftRunRow(e: e, d: d, r: r) }
            AnyView(RiftStatsCard(e: e))
        }
    }
}

struct RiftRunRow: View {
    let e: GameEngine
    let d: RiftDef
    let r: RiftRun
    var body: some View {
        let w = d.world(r.world), tw = d.world(r.toWorld)
        let g = w?.good(r.good)
        let route = r.future
            ? LS("{0} → {1} · {2}", LD(w?.name ?? ""), LD(tw?.name ?? ""), tw?.port(r.to)?.name ?? r.to)
            : LS("{0} · {1} → {2}", LD(w?.name ?? ""), w?.port(r.from)?.name ?? r.from, w?.port(r.to)?.name ?? r.to)
        let t = max(0, min(1, (e.state.day - r.departDay) / max(1, r.arriveDay - r.departDay)))
        let c = r.future ? RiftColor.main : (r.smuggle ? GameColor.amber : GameColor.mint)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: r.future ? "sparkles" : "shippingbox.fill").font(.caption.weight(.bold)).glassText(c)
                Text(route).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).glassText()
                Spacer(minLength: 0)
                Text(LS("还有 {0} 天", max(0, Int((r.arriveDay - e.state.day).rounded(.up))))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.75))
            }
            GlassMeter(value: t, color: c, height: 6)
            HStack(spacing: 6) {
                Pill(text: LS("{0} 箱{1}", r.crates, LD(g?.name ?? r.good)), symbol: "shippingbox.fill", color: .white)
                if r.smuggle && !r.future { Pill(text: LS("走私"), symbol: "eye.slash.fill", color: GameColor.amber) }
                if r.future { Pill(text: LS("穿过裂隙"), symbol: "hourglass", color: RiftColor.main) }
            }
        }
        .sheetCard()
    }
}

struct RiftStatsCard: View {
    let e: GameEngine
    var body: some View {
        let s = e.rift
        return HStack(spacing: 8) {
            RiftStat(label: LS("送到"), value: "\(s?.delivered ?? 0)", color: GameColor.mint)
            RiftStat(label: LS("被扣"), value: "\(s?.seized ?? 0)", color: GameColor.coral)
            RiftStat(label: LS("回响"), value: "\(s?.echoes.count ?? 0)", color: RiftColor.main)
        }
    }
}

struct RiftStat: View {
    let label: String
    let value: String
    let color: Color
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).monospacedDigit().glassText(color)
            Text(label).font(.caption2).glassText(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10).gamePanel(16)
    }
}

// MARK: 回响

struct RiftEchoesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: RiftDef
    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(LS("过去影响现在")).font(.headline).glassText()
                Text(LS("在过去的世界里，锚点到 {0} 级以后，可以花钱留下一处回响：当年的布局在地球这一局里变成一点好处。一局最多 {1} 处，每个世界最多 {2} 处，每处让悖论值涨 {3}。", d.echoLevel, d.maxEchoes, d.echoesPerWorld, Int(d.echoParadox)))
                    .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Text(LS("已经留下 {0} / {1} 处", e.rift?.echoes.count ?? 0, d.maxEchoes)).font(.caption.weight(.bold)).glassText(RiftColor.main)
            }
            .sheetCard(tint: RiftColor.main)
            ForEach(d.worlds.filter(\.past)) { w in
                ForEach(w.echoes ?? []) { echo in
                    RiftEchoCard(game: game, e: e, w: w, echo: echo)
                }
            }
        }
    }
}

struct RiftEchoCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let w: RiftWorldDef
    let echo: RiftEchoDef
    var body: some View {
        let placed = e.rift?.echoes.contains(echo.id) == true
        let reason = e.canPlaceEcho(w.id, echo.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: w.symbol).font(.caption).glassText(RiftColor.world(w))
                Text(LD(echo.name)).font(.subheadline.weight(.semibold)).glassText()
                Spacer(minLength: 0)
                Text(LD(w.name)).font(.caption2).glassText(.white.opacity(0.6))
            }
            Text(LD(echo.text)).font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            if placed {
                Pill(text: LS("已经留下"), symbol: "checkmark.seal.fill", color: GameColor.mint)
            } else {
                SpaceActionButton(title: LS("留下回响 {0}", Money.format(echo.cost)), symbol: "waveform.path", tint: reason == nil ? RiftColor.main : .white.opacity(0.5)) {
                    if let reason { game.showToast(reason); return }
                    game.act { _ = $0.placeEcho(w.id, echo.id) }
                }
                if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
            }
        }
        .sheetCard(tint: placed ? GameColor.mint : nil)
    }
}

// MARK: 时序

struct RiftChronoPane: View {
    let e: GameEngine
    let d: RiftDef
    var body: some View {
        VStack(spacing: 12) {
            AnyView(RiftParadoxCard(e: e, d: d))
            AnyView(RiftChronoCard(e: e, d: d))
            AnyView(RiftLogCard(e: e))
        }
    }
}

struct RiftParadoxCard: View {
    let e: GameEngine
    let d: RiftDef
    var body: some View {
        let v = e.rift?.paradox ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("悖论值"), symbol: "infinity", color: RiftColor.heat(v), trailing: "\(Int(v)) / \(Int(d.paradoxRepair))")
            GlassMeter(value: v / d.paradoxRepair, color: RiftColor.heat(v))
            Text(LS("超前货每箱让悖论值涨 {0}，留回响也会涨；每天自己降 {1}。到 {2} 时时间线会自我修复，抹掉你在过去最大的一处产业。", String(format: "%.1f", d.paradoxPerCrate), String(format: "%.2f", d.paradoxDecay), Int(d.paradoxRepair)))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            if (e.rift?.repairs ?? 0) > 0 { Text(LS("时间线已经修复过 {0} 次", e.rift?.repairs ?? 0)).font(.caption2.weight(.semibold)).glassText(GameColor.coral) }
        }
        .sheetCard()
    }
}

struct RiftChronoCard: View {
    let e: GameEngine
    let d: RiftDef
    var body: some View {
        let v = e.rift?.chrono ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("时序署的热度"), symbol: "eye.fill", color: RiftColor.heat(v), trailing: "\(Int(v))")
            GlassMeter(value: v / 100, color: RiftColor.heat(v))
            Text(LS("时序署专门追穿越的人。每送到一趟货热度都会涨，走私和超前货涨得更多。到 {0} 会突袭一个锚点：降一级、查封 20 天。", Int(d.raidHeat)))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard()
    }
}

struct RiftLogCard: View {
    let e: GameEngine
    var body: some View {
        let log = e.rift?.log ?? []
        return VStack(alignment: .leading, spacing: 5) {
            PaneHeader(title: LS("裂隙日志"), symbol: "list.bullet.rectangle", color: .white)
            if log.isEmpty { Text(LS("还没有记录")).font(.caption).glassText(.white.opacity(0.6)) }
            ForEach(Array(log.prefix(14).enumerated()), id: \.offset) { _, line in
                Text(LD(line)).font(.caption2).glassText(.white.opacity(0.78)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheetCard()
    }
}

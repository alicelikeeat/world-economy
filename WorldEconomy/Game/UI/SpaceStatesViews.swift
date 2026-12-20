import SwiftUI

// MARK: - 1.16 太空篇：星球上的国家、贸易协定、星城之间直达的运单
// 每一块都是单独的小 View，body 里不嵌太深。

struct SpaceStatesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: SpaceDef
    var body: some View {
        VStack(spacing: 12) {
            AnyView(SpaceStatesIntro(e: e))
            ForEach(d.bodies) { b in
                SpaceStateCard(game: game, e: e, b: b)
            }
        }
    }
}

struct SpaceStatesIntro: View {
    let e: GameEngine
    var body: some View {
        let sd = e.statesDef
        return VStack(alignment: .leading, spacing: 6) {
            Text(LS("在星球上建国")).font(.headline).glassText()
            Text(LS("在一颗星球上有一座 {0} 级的前哨，就能在那里建国：那颗星球的星城不收你的税，轨道海关查得松一半，前哨多产 {1}%，国家有自己的国库、预算、太空港和星际债券，经营不好会破产清算。AI 商会也会在别的星球建国，那里的税和查缉会变严，可以和它们签贸易协定。", sd?.foundLevel ?? 3, Int(((sd?.myOutput ?? 0) * 100).rounded())))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            Text(LS("你的国家 {0} 个 · AI 商会的国家 {1} 个", e.myPlanetStates.count, e.spaceNations.count - e.myPlanetStates.count)).font(.caption.weight(.bold)).glassText(GameColor.sky)
            if let h = e.space?.holdings, !h.isEmpty {
                Text(LS("拍来的太空港股份 {0} 份，每天带来 {1}", h.count, Money.format((h.reduce(0) { $0 + $1.income } * 100).rounded() / 100))).font(.caption2).glassText(GameColor.amber)
            }
        }
        .sheetCard(tint: GameColor.sky)
    }
}

struct SpaceNationPill: View {
    let n: SpaceNation
    var body: some View {
        if n.mine {
            Pill(text: LS("你的国家：{0}", LD(n.name)), symbol: "flag.fill", color: GameColor.mint)
        } else {
            Pill(text: LS("{0}的国家：{1}", n.ownerName, LD(n.name)) + (n.treaty ? LS(" · 有协定") : ""), symbol: "flag.fill", color: n.treaty ? GameColor.amber : GameColor.coral)
        }
    }
}

struct SpaceStateCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let b: SpaceBodyDef
    var body: some View {
        let n = e.spaceNation(on: b.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(SpaceColor.body(b)).frame(width: 14, height: 14)
                Text(LD(b.name)).font(.headline).glassText()
                Spacer(minLength: 0)
                Text(LS("最高前哨 {0} 级", e.topOutpostLevel(b.id))).font(.caption2).glassText(.white.opacity(0.65))
            }
            if let n { AnyView(SpaceNationPill(n: n)) }
            AnyView(SpaceStateActions(game: game, e: e, b: b, n: n))
        }
        .sheetCard(tint: n.map { $0.mine ? GameColor.mint : ($0.treaty ? GameColor.amber : GameColor.coral) })
    }
}

struct SpaceStateActions: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let b: SpaceBodyDef
    let n: SpaceNation?
    var body: some View {
        let sd = e.statesDef
        return VStack(alignment: .leading, spacing: 6) {
            if let n, n.mine {
                Text(LS("从第 {0} 天起是你的国家。这里的星城不收你的税。", n.founded)).font(.caption).glassText(.white.opacity(0.75))
                AnyView(PlanetSummaryLine(e: e, n: n))
                if n.econ != nil { AnyView(PlanetManageButton(game: game, bodyID: b.id)) }
            } else if let n {
                AnyView(PlanetSummaryLine(e: e, n: n))
                if !n.treaty {
                    SpaceActionButton(title: LS("签贸易协定 {0}", Money.format(sd?.treatyCost ?? 0)), symbol: "signature", tint: GameColor.amber) {
                        run(e.canSignTreaty(b.id)) { _ = $0.signTreaty(b.id) }
                    }
                    Text(LS("签了以后，那里的税从 ×{0} 降到 ×{1}，查缉也松一些。还要 {2} 影响力。", String(format: "%.2f", sd?.aiTax ?? 1), String(format: "%.2f", sd?.treatyTax ?? 1), Int(sd?.treatyInfluence ?? 0))).font(.caption2).glassText(.white.opacity(0.65))
                } else {
                    Text(LS("已经签了贸易协定")).font(.caption).glassText(GameColor.amber)
                }
            } else {
                let reason = e.canFoundState(b.id)
                SpaceActionButton(title: LS("建国 {0}", Money.format(e.foundCost(b.id))), symbol: "flag.fill", tint: reason == nil ? GameColor.mint : .white.opacity(0.5)) {
                    run(reason) { _ = $0.foundState(b.id) }
                }
                Text(LS("国名：{0} · 还要 {1} 影响力", LD(e.stateName(b.id, ai: false)), Int(sd?.foundInfluence ?? 0))).font(.caption2).glassText(.white.opacity(0.65))
                if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
            }
        }
    }

    private func run(_ reason: String?, _ f: @escaping (inout GameEngine) -> Void) {
        if let reason { game.showToast(reason); return }
        game.act(f)
    }
}

// MARK: 直达运单

struct InterShipSheet: View {
    @ObservedObject var game: GameController
    let from: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AnyView(list)
                .navigationTitle(LS("直达别的星城"))
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var list: some View {
        ScrollView {
            if let e = game.engine, let d = e.spaceDef, let a = d.colony(from) {
                VStack(spacing: 12) {
                    Text(LS("把{0}前哨的{1}直接运到别的星球上想要它的星城，不用先回地球。按那里的税交税，自己的国家不收。", LD(a.name), LD(d.resource(a.resource)?.name ?? "")))
                        .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(e.interDestinations(from: from)) { c in
                        InterRow(game: game, e: e, from: from, c: c, done: { dismiss() })
                    }
                }
                .padding(16)
            }
        }
    }
}

struct InterRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let from: String
    let c: ColonyDef
    let done: () -> Void
    var body: some View {
        let q = e.interQuote(from: from, to: c.id)
        let reason = e.canShipInter(from: from, to: c.id)
        let b = e.colonyBody(c)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(LD(c.name)).font(.subheadline.weight(.semibold)).glassText()
                Text(LD(b?.name ?? "")).font(.caption2).glassText(.white.opacity(0.6))
                Spacer(minLength: 0)
                Text(LS("{0} 天到", q?.days ?? 0)).font(.caption2).monospacedDigit().glassText(.white.opacity(0.75))
            }
            HStack(spacing: 6) {
                Pill(text: LS("{0} 舱", q?.pods ?? 0), symbol: "shippingbox.fill", color: .white)
                Pill(text: LS("净赚 {0}", Money.format(q?.net ?? 0)), symbol: "banknote.fill", color: (q?.net ?? 0) >= 0 ? GameColor.mint : GameColor.coral)
                if let n = b.flatMap({ e.spaceNation(on: $0.id) }) { SpaceNationPill(n: n) }
            }
            SpaceActionButton(title: LS("发货"), symbol: "arrow.triangle.swap", tint: reason == nil ? GameColor.purple : .white.opacity(0.5)) {
                if let reason { game.showToast(reason); return }
                let (f, t) = (from, c.id)
                game.act { _ = $0.shipInter(from: f, to: t) }
                done()
            }
            if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
        }
        .sheetCard()
    }
}

/// 地方不够时只显示图标的标签（同一个类型，不让主画面的视图类型变深）
struct CompactLabelStyle: LabelStyle {
    let iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
            if !iconOnly { configuration.title }
        }
    }
}

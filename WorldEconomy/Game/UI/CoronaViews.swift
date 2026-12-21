import SwiftUI

// MARK: - 1.17 太空篇支线：日冕族和近日轨道站
// 每一块都是单独的小 View，body 里不嵌太深。

enum CoronaColor {
    static let sun = Color(red: 1, green: 0.62, blue: 0.25)
}

/// 星图页里的一行：近日轨道站
struct CoronaRow: View {
    let e: GameEngine
    var body: some View {
        let c = e.corona
        return HStack(spacing: 12) {
            Image(systemName: "sun.max.fill").font(.title3).glassText(CoronaColor.sun)
                .frame(width: 34, height: 34).gameGlass(Circle(), tint: CoronaColor.sun)
            VStack(alignment: .leading, spacing: 3) {
                Text(LS("近日轨道站 · 日冕族")).font(.headline).glassText()
                Text(e.hasStation ? LS("共鸣度 {0} · 日辉晶 {1} 块", Int(c?.resonance ?? 0), Int(c?.crystals ?? 0)) : LS("水星的前哨满级以后才能建"))
                    .font(.caption2).glassText(.white.opacity(0.7))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.5))
        }
        .sheetCard(tint: e.hasStation ? CoronaColor.sun : nil)
    }
}

struct CoronaPage: View {
    @ObservedObject var game: GameController
    var body: some View {
        ScrollView {
            if let e = game.engine, let d = e.coronaDef {
                VStack(spacing: 12) {
                    AnyView(CoronaHero(e: e))
                    if e.hasStation {
                        AnyView(CoronaResonanceCard(e: e, d: d))
                        AnyView(CoronaExchangeCard(game: game, e: e))
                        AnyView(CoronaCrystalCard(game: game, e: e))
                        AnyView(CoronaStormCard(e: e, d: d))
                    } else {
                        AnyView(CoronaBuildCard(game: game, e: e, d: d))
                    }
                    AnyView(CoronaLayersCard(e: e))
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .navigationTitle(LS("近日轨道站"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CoronaHero: View {
    let e: GameEngine
    static let sun = SpaceBodyDef(id: "sun", name: "太阳", symbol: "sun.max.fill", blurb: "", travelDays: 0, fuelPerPod: 0, markup: 1,
                                  windowEvery: nil, windowDays: nil, slingshot: nil, color: [1, 0.62, 0.22], orbit: 0, period: 25, texture: nil)
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlanetSceneView(planet: Self.sun, colonies: [], outposts: []).frame(height: 230)
            Text(LS("日冕族住在太阳表面上方的磁场环里，身体是被磁场束住的等离子体和带电尘埃，会发光。它们不懂钱，看重的是「秩序」：有规律的结构、清楚的图案、稳定的节奏。"))
                .font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            Text(LS("设定参考：有物理学家用电脑模拟发现，等离子体里的带电尘埃会自己排成螺旋，还会分裂。现实里没有人在太阳里找到过生命，这里是游戏的想象。"))
                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard(tint: CoronaColor.sun)
    }
}

struct CoronaBuildCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let d: CoronaDef
    var body: some View {
        let reason = e.canBuildStation()
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("建近日轨道站"), symbol: "antenna.radiowaves.left.and.right", color: CoronaColor.sun)
            Text(LS("先在水星的晨昏线城建前哨并升到 {0} 级，再花钱建近日轨道站，就能收到日冕族的信号。这是太空篇的支线，不影响输赢。", d.stationLevel))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            SpaceActionButton(title: LS("建近日轨道站 {0}", Money.format(d.stationCost)), symbol: "sun.max.fill", tint: reason == nil ? CoronaColor.sun : .white.opacity(0.5)) {
                if let reason { game.showToast(reason); return }
                game.act { _ = $0.buildStation() }
            }
            if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
        }
        .sheetCard()
    }
}

struct CoronaResonanceCard: View {
    let e: GameEngine
    let d: CoronaDef
    var body: some View {
        let c = e.corona
        let v = c?.resonance ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("共鸣度"), symbol: "waveform", color: CoronaColor.sun, trailing: "\(Int(v)) / 100")
            GlassMeter(value: v / 100, color: CoronaColor.sun)
            Text(LS("每换一块日辉晶涨 {0}。到 {1} 以后，太阳风暴来之前会提前预警；低于 {2} 时，风暴可能毁掉一班货船。{3} 天不交换就会慢慢降。", String(format: "%.1f", d.resonancePerCrystal), Int(d.warnResonance), Int(d.lossResonance), d.idleDays))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            if c?.silent == true { Text(LS("你帮科研机构抓走了一只日冕族，它们不再回应你。")).font(.caption.weight(.semibold)).glassText(GameColor.coral) }
            if c?.research == "sabotaged" { Text(LS("你搅黄过科研机构的磁场笼，日冕族记得。")).font(.caption2).glassText(GameColor.mint) }
        }
        .sheetCard()
    }
}

struct CoronaExchangeCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("交换秩序数据"), symbol: "arrow.left.arrow.right", color: CoronaColor.sun, trailing: LS("交换过 {0} 次", e.corona?.exchanges ?? 0))
            Text(LS("同一份数据给第二次就不值钱了。要不断开新航线、建新前哨和安全屋，才有新的秩序可以换。"))
                .font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            ForEach(GameEngine.OrderKind.allCases) { k in
                CoronaExchangeRow(game: game, e: e, k: k)
            }
        }
        .sheetCard()
    }
}

struct CoronaExchangeRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let k: GameEngine.OrderKind
    var body: some View {
        let reason = e.canExchange(k)
        let v = Int(e.orderValue(k))
        return HStack(spacing: 8) {
            Image(systemName: k.symbol).font(.caption).glassText(CoronaColor.sun).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(k.title).font(.subheadline.weight(.semibold)).glassText()
                Text(reason == nil ? LS("能换 {0} 块", v) : LD(reason ?? "")).font(.caption2).lineLimit(2).glassText(reason == nil ? GameColor.mint : .white.opacity(0.6))
            }
            Spacer(minLength: 0)
            Button {
                if let reason { game.showToast(reason); return }
                game.act { _ = $0.exchange(k) }
            } label: {
                Text(LS("交换")).font(.caption.weight(.semibold)).glassText(reason == nil ? CoronaColor.sun : .white.opacity(0.5))
                    .padding(.horizontal, 14).padding(.vertical, 8).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: reason == nil ? CoronaColor.sun : nil, interactive: true)
        }
    }
}

struct CoronaCrystalCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        let c = e.corona
        let r = e.coronaDef.flatMap { e.spaceDef?.resource($0.crystal) }
        let reason = e.canShipCrystals()
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LD(r?.name ?? ""), symbol: "sun.max.fill", color: CoronaColor.sun, trailing: LS("{0} / {1} 块", Int(c?.crystals ?? 0), Int(e.coronaDef?.maxStock ?? 0)))
            Text(LD(r?.blurb ?? "")).font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            Text(LS("运回地球一块卖 {0}", Money.format(r?.price ?? 0))).font(.caption2).glassText(GameColor.mint)
            SpaceActionButton(title: LS("运回地球 {0} 块", e.crystalPods()), symbol: "arrow.down.to.line", tint: reason == nil ? GameColor.mint : .white.opacity(0.5)) {
                if let reason { game.showToast(reason); return }
                game.act { _ = $0.shipCrystals() }
            }
            if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
        }
        .sheetCard()
    }
}

struct CoronaStormCard: View {
    let e: GameEngine
    let d: CoronaDef
    var body: some View {
        let c = e.corona
        let left = max(0, (c?.nextStorm ?? 0) - e.state.dayInt)
        let known = (c?.resonance ?? 0) >= d.warnResonance && c?.silent != true
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("太阳风暴"), symbol: "tornado", color: e.stormActive ? GameColor.coral : GameColor.amber, trailing: LS("已经刮过 {0} 场", c?.storms ?? 0))
            if e.stormActive {
                Text(LS("风暴正在刮，轨道海关停摆，走私的好机会。")).font(.caption.weight(.semibold)).glassText(GameColor.coral)
            } else if known {
                Text(LS("日冕族告诉你：下一场风暴大约 {0} 天后到。", left)).font(.caption).glassText(GameColor.mint)
            } else {
                Text(LS("共鸣度到 {0} 以后，日冕族会提前告诉你风暴什么时候来。", Int(d.warnResonance))).font(.caption).glassText(.white.opacity(0.7))
            }
            Text(LS("风暴是日冕族成群迁徙掀起来的：在天上的货船会晚到 {0} 天（有预警时减半），轨道海关停摆 {1} 天。", d.stormDelay, d.stormDays))
                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard()
    }
}

struct CoronaLayersCard: View {
    let e: GameEngine
    var body: some View {
        let deep = e.corona?.deep == true
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("日冕族的三层"), symbol: "circle.circle", color: CoronaColor.sun)
            CoronaLayerLine(name: LS("日冕层"), text: LS("磁场环里，最年轻、最好奇，最先和你接触。"), on: e.hasStation)
            CoronaLayerLine(name: LS("光球层"), text: LS("太阳表面上一片会动的花纹，太阳风暴就是它们引起的。"), on: (e.corona?.storms ?? 0) > 0)
            CoronaLayerLine(name: LS("深层"), text: deep ? LS("太阳深处最古老的一群，已经对你说过话。") : LS("太阳深处最古老的一群，只在传说里。"), on: deep)
        }
        .sheetCard()
    }
}

struct CoronaLayerLine: View {
    let name: String
    let text: String
    let on: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: on ? "sun.max.fill" : "sun.min").font(.caption).glassText(on ? CoronaColor.sun : .white.opacity(0.5))
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.caption.weight(.bold)).glassText(on ? .white : .white.opacity(0.6))
                Text(text).font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

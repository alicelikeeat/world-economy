import Foundation

// MARK: - 1.14 太空篇：截图演示和胜率模拟

/// 胜率模拟用的开关：对照时关掉测试玩家的建国、直达航线，以及 AI 商会建国
enum SpaceSimFlags {
    static var botStates = true
    static var botInter = true
    static var aiStates = true
}

extension GameEngine {
    /// 一个简单的太空玩家：有空位就发最赚钱的一班，钱够就建前哨、升级、运回资源
    mutating func spaceAutoStep(smuggleEvery: Int = 3) {
        guard let d = spaceDef, isSpaceGame else { return }
        // 发射场
        let lv = space?.padLevel ?? 1
        if lv < d.pads.count, canUpgradePad() == nil, state.cash > d.pad(lv + 1).cost * 2.2 { _ = upgradePad() }
        // 前哨：先建没有的，再升级
        for c in d.colonies.sorted(by: { $0.outpostCost < $1.outpostCost }) {
            if outpost(c.id) == nil {
                if state.cash > c.outpostCost + 50, canBuildOutpost(c.id) == nil { _ = buildOutpost(c.id) }
            } else if let o = outpost(c.id), state.cash > outpostUpgradeCost(c, o) * 1.8, canUpgradeOutpost(c.id) == nil {
                _ = upgradeOutpost(c.id)
            }
        }
        // 1.16：能建国就建国，别人的国家钱够就签协定
        if let sd = d.states, SpaceSimFlags.botStates {
            for b in d.bodies where canFoundState(b.id) == nil && state.cash > foundCost(b.id) * 1.1 { _ = foundState(b.id) }
            for n in spaceNations where !n.mine && !n.treaty && state.cash > sd.treatyCost * 2.5 && canSignTreaty(n.body) == nil { _ = signTreaty(n.body) }
            // 1.19：星球国家的账
            autoManagePlanets()
        }
        // 1.17：日冕族支线：建近日轨道站，有新数据就交换，攒够就把日辉晶运回地球
        if let cd = d.corona {
            if !hasStation && canBuildStation() == nil && state.cash > cd.stationCost * 1.5 { _ = buildStation() }
            if hasStation {
                for k in OrderKind.allCases where canExchange(k) == nil && orderValue(k) >= 2 { _ = exchange(k) }
                if crystalPods() >= max(3, podCapacity / 2) && canShipCrystals() == nil { _ = shipCrystals() }
            }
        }
        // 运资源：直达别的星城更赚就走直达，否则运回地球
        for o in space?.outposts ?? [] where homePods(o.colony) >= max(2, podCapacity / 2) {
            guard let c = d.colony(o.colony), let r = d.resource(c.resource), let b = colonyBody(c) else { continue }
            let pods = homePods(o.colony)
            // 按每天赚多少比：直达路远，占着发射场的航班位更久
            let home = (r.price * Double(pods) * 0.95 - fuelCost(b, pods: pods, slingshot: false, homebound: true)) / Double(max(1, b.travelDays))
            let best = interDestinations(from: o.colony).compactMap { dst in interQuote(from: o.colony, to: dst.id).map { (dst.id, $0.net / Double(max(1, $0.days))) } }
                .filter { canShipInter(from: o.colony, to: $0.0) == nil }.max { $0.1 < $1.1 }
            // 直达只在发射场还空着两个以上航班位时走，免得挤掉更赚钱的地球货航班
            if SpaceSimFlags.botInter, flightsInAir <= flightSlots - 2, let best, best.1 > home * 1.1 { _ = shipInter(from: o.colony, to: best.0) }
            else if canShipHome(o.colony) == nil { _ = shipHome(o.colony) }
        }
        // 外星商船
        if let a = space?.alien, !a.traded, alienStock().pods >= 4 { sellToAlien() }
        if canBuyBoon() == nil, let b = space?.alien?.boon, let def = d.boon(b), state.cash > def.cost * 2 { buyBoon() }
        // 发货：挑一路平安时赚得最多的；还差星球时，优先往还没前哨的星球送货
        let coveredBodies = Set((space?.outposts ?? []).compactMap { d.colony($0.colony)?.body })
        let needBodies = coveredBodies.count < spaceWinBodies
        let needPosts = (space?.outposts.count ?? 0) < spaceWinColonies
        var tries = 0
        while flightsInAir < flightSlots && tries < 4 {
            tries += 1
            var best: (String, String, Bool, Double)? = nil
            for c in d.colonies {
                guard let b = colonyBody(c), windowOpen(b) else { continue }
                for (g, _) in c.demand where state.unlockedGoods.contains(g) {
                    let smug = state.nextID % smuggleEvery == 0 && heat(c.id) < 50
                    guard let q = quote(colony: c.id, good: g, pods: podCapacity, smuggle: smug, escort: smug, slingshot: false),
                          q.total < state.cash - 20 else { continue }
                    var perDay = q.net / Double(max(1, q.days))
                    if needBodies && !coveredBodies.contains(c.body) && q.net > 0 { perDay = perDay * 20 + 5 }
                    else if needPosts && outpost(c.id) == nil && q.net > 0 { perDay = perDay * 2.5 + 0.5 }
                    if perDay > (best?.3 ?? 0) { best = (c.id, g, smug, perDay) }
                }
            }
            guard let pick = best else { break }
            if !launch(colony: pick.0, good: pick.1, pods: podCapacity, smuggle: pick.2, escort: pick.2, slingshot: false) { break }
        }
    }
}

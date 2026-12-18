import Foundation

// MARK: - 1.14 太空篇：截图演示和胜率模拟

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
        // 运回资源
        for o in space?.outposts ?? [] where homePods(o.colony) >= max(2, podCapacity / 2) {
            if canShipHome(o.colony) == nil { _ = shipHome(o.colony) }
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

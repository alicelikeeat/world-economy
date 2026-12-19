import Foundation

// MARK: - 1.15 多重宇宙篇：截图演示和胜率模拟

extension GameEngine {
    /// 一个简单的多重宇宙玩家：每个世界先建锚点，有空位就派最赚钱的一趟，钱够就升级、留回响
    mutating func riftAutoStep(futureParadoxCap: Double = 60, chronoCap: Double = 72) {
        guard let d = riftDef, isRiftGame else { return }
        let paradox = rift?.paradox ?? 0
        let chrono = rift?.chrono ?? 0

        // 锚点：每个世界先建一个，建在最赚钱的货的原产港
        for w in d.worlds where anchors(in: w.id).isEmpty {
            let cost = anchorBuildCost(w.id)
            guard state.cash > cost + 40 else { continue }
            if let port = bestSourcePort(w), canBuildAnchor(w.id, port) == nil { _ = buildAnchor(w.id, port) }
        }
        // 升级：先补还没够级别的世界
        let byNeed = d.worlds.sorted { topLevel($0.id) < topLevel($1.id) }
        for w in byNeed {
            guard let a = anchors(in: w.id).max(by: { $0.level < $1.level }), a.level < d.maxLevel else { continue }
            let need = a.level < riftWinLevel
            if state.cash > anchorUpgradeCost(a) * (need ? 1.3 : 2.2), canUpgradeAnchor(w.id, a.port) == nil { _ = upgradeAnchor(w.id, a.port) }
        }
        // 第二个锚点：多一趟的空位
        for w in d.worlds where anchors(in: w.id).count == 1 && topLevel(w.id) >= 2 {
            let cost = anchorBuildCost(w.id)
            guard state.cash > cost * 3 else { continue }
            let mine = Set(anchors(in: w.id).map(\.port))
            if let p = w.livePorts.first(where: { port in !mine.contains(port.id) && w.goods.contains { g in g.from.contains(port.id) } }), canBuildAnchor(w.id, p.id) == nil {
                _ = buildAnchor(w.id, p.id)
            }
        }
        // 回响
        if paradox < 45 {
            for w in d.worlds where w.past {
                for e in w.echoes ?? [] where state.cash > e.cost * 2.5 && canPlaceEcho(w.id, e.id) == nil {
                    _ = placeEcho(w.id, e.id)
                    break
                }
            }
        }
        // 派货
        for w in d.worlds {
            var tries = 0
            while runsActive(w.id) < runSlots(w.id) && tries < 4 {
                tries += 1
                var best: (from: String, toWorld: String, to: String, good: String, crates: Int, score: Double)? = nil
                for a in anchors(in: w.id) where anchorOpen(a) {
                    let cap = crateCapacity(w.id, a.port)
                    for g in w.goods {
                        for dst in riftDestinations(world: w.id, from: a.port, good: g.id) {
                            let fut = dst.world != w.id
                            if fut && paradox + Double(cap) * d.paradoxPerCrate >= futureParadoxCap { continue }
                            guard let q = riftQuote(world: w.id, from: a.port, toWorld: dst.world, to: dst.port, good: g.id, crates: cap),
                                  q.buy < state.cash - 15 else { continue }
                            if q.smuggle && chrono >= chronoCap { continue }
                            var ev = q.net
                            if q.smuggle {
                                let p = riftInterceptChance(w, toWorld: dst.world, to: dst.port)
                                ev = q.net * (1 - p) - q.buy * p
                            }
                            let score = ev / Double(max(1, q.days))
                            if score > (best?.score ?? 0) { best = (a.port, dst.world, dst.port, g.id, cap, score) }
                        }
                    }
                }
                guard let b = best else { break }
                if !sendRun(world: w.id, from: b.from, toWorld: b.toWorld, to: b.to, good: b.good, crates: b.crates) { break }
            }
        }
    }

    /// 一个世界里，哪个港口进货最赚钱
    private func bestSourcePort(_ w: RiftWorldDef) -> String? {
        var best: (String, Double)? = nil
        for g in w.goods {
            for src in g.from where w.port(src)?.drowned != true {
                let m = g.sell.filter { $0.key != src }.values.max() ?? 1
                let v = g.price * (m - 1)
                if v > (best?.1 ?? 0) { best = (src, v) }
            }
        }
        return best?.0 ?? w.livePorts.first?.id
    }
}

import Foundation

// MARK: - 当地政府施压 + 作弊
// 各国政府看到你的生意越做越大，会要求加税、查身份、查账、冻结账户、限制出境……
// 每张卡有好几种应对，能不能用要看灯塔手里的身份、安全屋、盟友、钱和影响力。

extension GameEngine {

    /// 每个国家对你施压的分量：渗透越深、越警觉，越可能找上门
    func governmentWeight(_ i: Int) -> Double {
        let p = state.countries[i].penetration
        guard p >= 0.05 || world.countries[i].id == state.agent.location else { return 0 }
        return max(0.05, p) * (state.countries[i].alert + 10) / 100
    }

    /// 今天的压力（0…1）
    var governmentPressure: Double {
        let total = world.countries.indices.reduce(0) { $0 + governmentWeight($1) }
        return min(1, total / 2)
    }

    mutating func maybeTriggerGovernment() {
        guard let defs = cfg.government, !defs.isEmpty else { return }
        let base = balance.governmentChancePerDay ?? 0
        guard state.rng.chance(base * difficulty.eventScale * governmentPressure * pressureScale) else { return }
        let day = state.lastSettledDay
        let active = Set(state.effects.map(\.title))
        var picks: [((EventDef, Int), Double)] = []
        for e in defs where day >= e.minDay {
            if let need = e.needsHunt, state.agent.huntLevel < need { continue }
            if e.atAgent == true {
                guard let i = idx(state.agent.location) else { continue }
                if let need = e.needsAlert, state.countries[i].alert < need { continue }
                picks.append(((e, i), e.weight * (1 + state.countries[i].alert / 50)))
            } else {
                let cands: [(Int, Double)] = world.countries.indices.compactMap { i in
                    let w = governmentWeight(i)
                    guard w > 0, state.countries[i].penetration >= 0.05 else { return nil }
                    if let need = e.needsAlert, state.countries[i].alert < need { return nil }
                    return (i, w)
                }
                guard let i = state.rng.weighted(cands) else { continue }
                picks.append(((e, i), e.weight))
            }
        }
        guard let (e, i) = state.rng.weighted(picks) else { return }
        let country = world.countries[i].id
        if active.contains(fill(e.title, country: country)) { return }
        startGovernment(e, country: country)
    }

    /// 触发一张当地政府施压卡（自动测试也会直接调用）
    mutating func startGovernment(_ e: EventDef, country: String) {
        let region = def(country)?.region
        let cost = max(2, (max(0, netWorth) * 0.04).rounded())
        let snapshot = self
        let f = { (s: String) in snapshot.fill(s, country: country, region: region, cost: cost) }
        let choices = (e.choices ?? []).map {
            ChoiceDef(label: f($0.label), effects: $0.effects, requires: $0.requires, hint: $0.hint.map(f), symbol: $0.symbol)
        }
        let title = f(e.title)
        news(title, .warn, concept: e.concept)
        state.governmentEvents = (state.governmentEvents ?? 0) + 1
        state.pending = PendingEvent(eventID: e.id, title: title, text: f(e.text), concept: e.concept, choices: choices,
                                     country: country, region: region, cost: cost, symbol: e.symbol, government: true)
    }

    // MARK: 选项条件

    /// 这个选项现在能不能选；不能就返回原因
    func choiceBlockReason(_ c: ChoiceDef, in p: PendingEvent) -> String? {
        let here = p.country ?? state.agent.location
        let place = name(here)
        // 1.18 国家经营的事件
        if let why = distressChoiceBlock(c) ?? voteChoiceBlock(c) ?? reportChoiceBlock(p, c) ?? auctionChoiceBlock(p, c) ?? planetChoiceBlock(p, c) { return why }
        for r in c.requires ?? [] {
            let parts = r.split(separator: ":", maxSplits: 1).map(String.init)
            let key = parts[0], arg = parts.count > 1 ? parts[1] : ""
            switch key {
            case "safehouseHere":
                if safehouse(in: here) == nil { return LS("在{0}没有安全屋", place) }
            case "otherSafehouse":
                if !state.safehouses.contains(where: { $0.country != here }) { return LS("没有别的安全屋可以去") }
            case "agentHere":
                if state.agent.location != here { return LS("灯塔不在{0}", place) }
            case "agentAway":
                if state.agent.location == here { return LS("灯塔就在{0}", place) }
            case "ally":
                if !isAlly(here) { return LS("{0}没有暗中帮灯塔的人", place) }
            case "notBurned":
                if state.agent.identity == nil { return LS("灯塔现在没有掩护身份") }
            case "identity":
                if state.agent.identity != arg { return LS("要用「{0}」身份", cfg.identity(arg).name) }
            case "spareIdentity":
                let spare = cfg.identities.contains { $0.id != state.agent.identity && identityAvailable($0.id) }
                if !spare { return LS("没有能马上换上的备用身份") }
            case "reputation":
                let n = Double(arg) ?? 0
                if state.agent.reputation < n { return LS("民间声望要到 {0}", Int(n)) }
            case "influence":
                let n = Double(arg) ?? 0
                if state.influence < n { return LS("影响力要到 {0}", Int(n)) }
            case "branch":
                if !isBranch(here) { return LS("{0}还不是你的分部", place) }
            case "notHQ":
                if here == state.hq { return LS("这里是总部，走不了") }
            case "smuggling":
                if !state.routes.contains(where: { $0.dest == here && $0.smuggling }) { return LS("没有走私货运往{0}", place) }
            case "routes":
                if !state.routes.contains(where: { $0.dest == here }) { return LS("没有航线通往{0}", place) }
            case "fakeDeathReady":
                if let why = canFakeDeath { return why }
            case "notBanned":
                if isTravelBanned { return LS("灯塔被限制出境") }
            default:
                break
            }
        }
        // 要花的钱
        var need = 0.0
        for ef in c.effects where ef.type == "cash" && ef.chance == nil && ef.amount < 0 {
            var v = -ef.amount
            if ef.scaleCost == true { v *= p.cost }
            if let s = ef.scaleNetWorth { v *= max(1, netWorth * s) }
            need += v
        }
        if need > 0 && state.cash < need { return LS("资金不够（要 {0}）", Money.format(need)) }
        if c.effects.contains(where: { $0.type == "influenceCost" }) {
            let n = c.effects.filter { $0.type == "influenceCost" }.reduce(0) { $0 + $1.amount }
            if state.influence < n { return LS("影响力不够（要 {0}）", Int(n)) }
        }
        return nil
    }

    // MARK: 效果

    mutating func applyGovernmentEffect(_ ef: EffectDef, pending p: PendingEvent) {
        let here = p.country ?? state.agent.location
        let ci = idx(here)
        let days = ef.days ?? 120
        let place = name(here)
        switch ef.type {
        case "influenceCost":
            state.influence = max(0, state.influence - ef.amount)
        case "tariffHike":
            addTimedEffect("tariffHike", days, here, ef.amount, LS("{0}对你的货加征 {1} 点关税", place, Int(ef.amount)))
        case "localSeizure":
            addTimedEffect("localSeizure", days, here, ef.amount, LS("{0}海关重点盯你的货", place))
        case "localSmugglePause":
            addTimedEffect("localSmugglePause", days, here, 0, LS("暂停往{0}走私", place))
        case "localPause":
            addTimedEffect("localPause", days, here, 0, LS("{0}暂停你的货进港", place))
        case "profitShare":
            addTimedEffect("profitShare", days, here, ef.amount, LS("{0}要分走 {1}% 的收入", place, Int(ef.amount * 100)))
        case "travelBan":
            addTimedEffect("travelBan", days, here, 0, LS("{0}限制灯塔出境", place))
        case "freeze":
            let amt = max(0, state.cash) * ef.amount
            guard amt > 0 else { break }
            state.cash -= amt
            addTimedEffect("frozen", days, here, amt, LS("{0}冻结了 {1}", place, Money.format(amt)))
        case "penetration":
            if let ci {
                let floor = here == state.hq ? balance.branchThreshold : 0
                state.countries[ci].penetration = min(1, max(floor, state.countries[ci].penetration + ef.amount))
            }
        case "stashSeize":
            if let i = state.safehouses.firstIndex(where: { $0.country == here }) {
                let lost = state.safehouses[i].stash * ef.amount
                state.safehouses[i].stash -= lost
                if lost > 0 { news(LS("{0}没收了藏在安全屋里的 {1}", place, Money.format(lost)), .bad) }
            }
        case "stashMove":
            // 把这里安全屋的钱转到别的安全屋
            if let i = state.safehouses.firstIndex(where: { $0.country == here }),
               let j = state.safehouses.firstIndex(where: { $0.country != here }) {
                state.safehouses[j].stash += state.safehouses[i].stash
                state.safehouses[i].stash = 0
            }
        case "safehouseLost":
            if state.safehouses.count > 1, let h = safehouse(in: here) {
                state.safehouses.removeAll { $0.id == h.id }
                if state.agent.location == here, let to = state.safehouses.first {
                    state.agent.location = to.country
                    state.agent.houseID = to.id
                }
                news(LS("灯塔放弃了{0}的安全屋", place), .warn)
            }
        case "agentFlee":
            agentFlee(from: here)
        case "fakeDeath":
            _ = fakeDeath()
        case "newIdentity":
            let fresh = cfg.identities.map(\.id).filter { $0 != state.agent.identity && identityAvailable($0) }
            if !fresh.isEmpty {
                if let old = state.agent.identity { state.agent.burned[old] = state.dayInt + Int(cfg.identityRules.burnDays) }
                state.agent.identity = fresh[state.rng.int(fresh.count)]
                state.agent.exposure = 0
                news(LS("灯塔连夜换上了「{0}」的身份", cfg.identity(state.agent.identity!).name), .info)
            }
        case "exposureCut":
            state.agent.exposure = max(0, state.agent.exposure - ef.amount)
        case "closeRoutes":
            for r in state.routes where r.dest == here { closeRoute(r.id) }
        case "stopSmuggling":
            for r in state.routes where r.dest == here && r.smuggling { setSmuggling(r.id, false) }
        case "enforcementPct":
            state.enforcement = min(100, max(0, state.enforcement * (1 + ef.amount)))
        default:
            break
        }
    }

    private mutating func addTimedEffect(_ kind: String, _ days: Int, _ target: String, _ value: Double, _ title: String) {
        state.effects.removeAll { $0.kind == kind && $0.target == target }
        state.effects.append(ActiveEffect(id: state.nextID, kind: kind, endsDay: Double(state.lastSettledDay + days),
                                          target: target, value: value, title: title))
        state.nextID += 1
    }

    /// 紧急撤离：不管冷却，躲到最安全的另一处安全屋
    mutating func agentFlee(from here: String) {
        let others = state.safehouses.filter { $0.country != here }
        guard let toH = others.min(by: { (cstate($0.country)?.alert ?? 0) < (cstate($1.country)?.alert ?? 0) }) else { return }
        let to = toH.country
        state.agent.location = to
        state.agent.houseID = toH.id
        state.agent.lastMoveDay = state.day
        if state.agent.huntLevel >= 2 {
            state.agent.huntCenter = agentPoint
            state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.moveBonusKm * 0.6)
        }
        news(LS("灯塔从{0}紧急撤离，躲进了{1}的安全屋", name(here), name(to)), .info)
    }

    /// 某国正在生效的政府措施（给国家面板显示）
    func governmentMeasures(_ country: String) -> [ActiveEffect] {
        let kinds: Set<String> = ["tariffHike", "localSeizure", "localSmugglePause", "localPause", "profitShare", "travelBan", "frozen"]
        return state.effects.filter { kinds.contains($0.kind) && $0.target == country }
    }

    // MARK: 作弊

    enum Cheat: String, CaseIterable, Identifiable {
        case cash, influence, calmCountry, calmWorld, clearEnforcement, invincible, unlockAll, spread, clearMeasures, clearOversight
        var id: String { rawValue }
        var title: String {
            switch self {
            case .cash: return LS("资金 +$500M")
            case .influence: return LS("影响力 +20")
            case .calmCountry: return LS("灯塔所在国家警觉清零")
            case .calmWorld: return LS("全世界警觉清零")
            case .clearEnforcement: return LS("全球执法归零，追捕解除")
            case .invincible: return LS("灯塔无敌（不会被捕）")
            case .unlockAll: return LS("解锁全部升级和货物")
            case .spread: return LS("所有已进入国家渗透 +20%")
            case .clearMeasures: return LS("取消所有政府措施")
            case .clearOversight: return LS("各地警察、海关、税务、情报监管清零")
            }
        }
        var symbol: String {
            switch self {
            case .cash: return "dollarsign.circle"
            case .influence: return "sparkles"
            case .calmCountry: return "mappin.and.ellipse"
            case .calmWorld: return "globe"
            case .clearEnforcement: return "shield.slash"
            case .invincible: return "figure.run"
            case .unlockAll: return "lock.open"
            case .spread: return "arrow.up.right.circle"
            case .clearMeasures: return "building.columns"
            case .clearOversight: return "shield.lefthalf.filled.slash"
            }
        }
    }

    mutating func applyCheat(_ c: Cheat) {
        state.cheated = true
        switch c {
        case .cash: state.cash += 500
        case .influence: state.influence += 20
        case .calmCountry:
            if let i = idx(state.agent.location) { state.countries[i].alert = 0 }
        case .calmWorld:
            for i in state.countries.indices { state.countries[i].alert = 0 }
        case .clearEnforcement:
            state.enforcement = 0
            state.agent.huntLevel = 0
            state.agent.huntCenter = nil
            state.agent.huntRadius = cfg.hunt.startRadiusKm
        case .invincible:
            state.invincible = !(state.invincible ?? false)
        case .unlockAll:
            for u in cfg.upgrades where (u.effects["noSmuggling"] ?? 0) == 0 { state.upgrades.insert(u.id) }
            for g in cfg.playableGoods { state.unlockedGoods.insert(g.id) }
        case .spread:
            for i in state.countries.indices where state.countries[i].penetration > 0.001 {
                state.countries[i].penetration = min(1, state.countries[i].penetration + 0.2)
            }
        case .clearMeasures:
            let kinds: Set<String> = ["tariffHike", "localSeizure", "localSmugglePause", "localPause", "profitShare", "travelBan"]
            for e in state.effects where e.kind == "frozen" { state.cash += e.value }
            state.effects.removeAll { kinds.contains($0.kind) || $0.kind == "frozen" }
        case .clearOversight:
            for i in state.countries.indices {
                state.countries[i].oversight = nil
                state.countries[i].oversightLevels = nil
            }
        }
        news(LS("（作弊）{0}", c.title), .info)
    }
}

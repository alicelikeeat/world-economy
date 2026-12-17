import Foundation

// MARK: - 1.12 基地和头目
// 安全屋可以改建成基地（1…5 级）。基地要有头目：从代理人里提拔，或者在当地找人。
// 头目用基地的金库自己在本国和邻国铺生意、结交人脉，每天按分成把钱交给你。
// 风险：头目可能叛变、被抓以后供出人脉，扩张时会和对手抢地盘。AI 商会也有自己的基地。

struct BaseBoss: Codable, Hashable {
    var name: String
    /// promoted = 从代理人提拔，local = 当地找的人
    var origin: String
    var business: Double      // 经营 0…1
    var stealth: Double       // 隐蔽 0…1
    var network: Double       // 人脉 0…1
    var ambition: Double      // 野心 0…1
    var loyalty: Double       // 忠诚 0…100
    var faith: String? = nil
    var since: Int
    var warned: Bool? = nil
}

struct BaseContact: Codable, Hashable, Identifiable {
    var id: Int
    var kind: String
    var name: String
    var country: String
    var strength: Double      // 0…1
    var since: Int
}

struct Base: Codable, Hashable, Identifiable {
    var id: Int
    var houseID: Int
    var country: String
    var city: String
    var point: GeoPoint
    var level: Int = 1
    var boss: BaseBoss? = nil
    var stance: String = "steady"
    var cut: String = "normal"
    var treasury: Double = 0
    var heat: Double = 0
    var contacts: [BaseContact] = []
    var founded: Int
    var lastActDay: Int
    var earned: Double = 0          // 基地一共赚了多少
    var paid: Double = 0            // 交给你多少
    var expanded: [String: Double] = [:]  // 国家 → 头目铺开的渗透
    var lastBonusDay: Int? = nil
    var log: [String] = []
    var candidates: [BaseBoss]? = nil
}

struct RivalBase: Codable, Hashable, Identifiable {
    var id: Int
    var rival: String
    var country: String
    var city: String
    var point: GeoPoint
    var level: Int = 1
    var boss: String
    var stance: String
    var founded: Int
}

struct BaseState: Codable, Hashable {
    var bases: [Base] = []
    var rivalBases: [RivalBase] = []
    var arrested: Int = 0
    var defected: Int = 0
    var turfWon: Int = 0
    var turfLost: Int = 0
    var lastRivalBuild: Int = 0
}

extension GameEngine {

    var basesDef: BasesDef? { cfg.bases }
    var baseWorld: BaseState { state.baseWorld ?? BaseState() }
    var bases: [Base] { baseWorld.bases }
    var rivalBases: [RivalBase] { baseWorld.rivalBases }
    func base(_ id: Int) -> Base? { bases.first { $0.id == id } }
    func base(house id: Int) -> Base? { bases.first { $0.houseID == id } }
    func bases(in country: String) -> [Base] { bases.filter { $0.country == country } }
    func rivalBases(in country: String) -> [RivalBase] { rivalBases.filter { $0.country == country } }

    /// 基地数量上限
    var baseCap: Int {
        guard let d = basesDef else { return 0 }
        let strong = state.countries.filter { $0.penetration >= 0.3 }.count
        return min(d.capMax, d.cap + strong / max(1, d.capPerCountries))
    }

    func canMakeBase(house id: Int) -> String? {
        guard let d = basesDef else { return LS("这个版本没有基地") }
        guard state.safehouses.contains(where: { $0.id == id }) else { return LS("找不到这间安全屋") }
        if base(house: id) != nil { return LS("这里已经是基地了") }
        if bases.count >= baseCap { return LS("基地最多 {0} 个，渗透过三成的国家多了能再加", baseCap) }
        if state.cash < d.cost(toLevel: 1) { return LS("改建要 {0}", Money.format(d.cost(toLevel: 1))) }
        return nil
    }

    func canUpgradeBase(_ id: Int) -> String? {
        guard let d = basesDef, let b = base(id) else { return LS("找不到基地") }
        if b.level >= 5 { return LS("已经是最高级") }
        if state.cash < d.cost(toLevel: b.level + 1) { return LS("资金不够") }
        return nil
    }

    /// 头目扩张能去的国家：本国，2 级起加邻国
    func baseReach(_ b: Base) -> [String] {
        var out = [b.country]
        if b.level >= 2 { out += def(b.country)?.neighbors ?? [] }
        return out
    }

    func contactCount(_ b: Base, _ kind: String) -> Int { b.contacts.filter { $0.kind == kind }.count }

    /// 一个国家里所有基地某类人脉的数量（海关内线、批发商这些作用在整个国家）
    func baseContacts(in country: String, _ kind: String) -> Double {
        bases.reduce(0.0) { s, b in s + (b.boss == nil ? 0 : b.contacts.filter { $0.kind == kind && $0.country == country }.reduce(0) { $0 + 0.5 + 0.5 * $1.strength }) }
    }

    /// 有头目坐镇的基地帮当地压住动静：每级让这个国家的警觉涨得慢 4%（最多慢 30%）
    func baseCover(_ country: String) -> Double {
        let lv = bases.reduce(0) { $0 + ($1.boss != nil && $1.country == country ? $1.level : 0) }
        return lv == 0 ? 1 : max(0.7, 1 - 0.04 * Double(lv))
    }

    /// 海关内线让这个国家的查扣少一些（最多少 30%）
    func baseSeizureFactor(_ country: String) -> Double { max(0.7, 1 - 0.12 * baseContacts(in: country, "customs")) }
    /// 批发商让这里的库存卖得快
    func baseSellBoost(_ country: String) -> Double { 1 + min(0.9, 0.3 * baseContacts(in: country, "trader")) }

    /// 每天的收入（交分成之前）
    func baseIncome(_ b: Base) -> Double {
        guard let d = basesDef, let boss = b.boss else { return 0 }
        let pen = cstate(b.country)?.penetration ?? 0
        let banker = Double(contactCount(b, "banker"))
        let st = d.stance(b.stance)
        return d.incomePerLevel * Double(b.level) * (0.5 + boss.business) * (0.4 + pen) * st.income * (1 + 0.12 * banker)
    }

    /// 被抓的风险（每天）
    func baseArrestChance(_ b: Base) -> Double {
        guard let d = basesDef, let boss = b.boss, b.heat > d.arrestHeat else { return 0 }
        let police = Double(contactCount(b, "police"))
        return (b.heat - d.arrestHeat) * d.arrestRate * (1 - 0.5 * boss.stealth) * max(0.3, 1 - 0.15 * police)
    }

    func baseName(_ b: Base) -> String { LS("{0}基地", b.city) }

    /// 提拔候选：待命的代理人
    func promotable(for b: Base) -> [Operative] {
        operatives.filter { $0.status == .idle && ($0.country == b.country || (def(b.country)?.neighbors.contains($0.country) ?? false)) }
    }

    func bossFrom(_ o: Operative) -> BaseBoss {
        let sd = opDef.specialty(o.specialty)
        let biz = ["finance", "ceo", "minister", "president"].contains(o.specialty) ? 0.25 : 0.0
        let net = ["lawyer", "customs", "minister", "spy", "president"].contains(o.specialty) ? 0.2 : 0.0
        let st = ["hacker", "spy"].contains(o.specialty) ? 0.25 : 0.0
        return BaseBoss(name: o.codename, origin: "promoted",
                        business: min(1, 0.25 + 0.5 * o.skill + biz),
                        stealth: min(1, 0.25 + 0.4 * o.skill + st),
                        network: min(1, 0.2 + 0.45 * o.skill + net + Double(sd.level - 1) * 0.1),
                        ambition: o.ambition ?? 0.3,
                        loyalty: min(100, o.loyalty + 8),
                        faith: o.faith, since: state.dayInt)
    }

    // MARK: 操作

    @discardableResult
    mutating func makeBase(house id: Int) -> Bool {
        guard canMakeBase(house: id) == nil, let d = basesDef, let h = state.safehouses.first(where: { $0.id == id }) else { return false }
        state.cash -= d.cost(toLevel: 1)
        let b = Base(id: state.nextID, houseID: h.id, country: h.country, city: h.city ?? name(h.country),
                     point: housePoint(h), founded: state.dayInt, lastActDay: state.dayInt,
                     log: [LS("第 {0} 天：安全屋改建成基地", state.dayInt)])
        state.nextID += 1
        var w = baseWorld
        w.bases.append(b)
        state.baseWorld = w
        withBase(b.id) { $0.candidates = nil }
        refreshCandidates(b.id)
        news(LS("{0}的安全屋改建成了基地，还缺一个头目", b.city), .good)
        return true
    }

    @discardableResult
    mutating func upgradeBase(_ id: Int) -> Bool {
        guard canUpgradeBase(id) == nil, let d = basesDef, let b = base(id) else { return false }
        state.cash -= d.cost(toLevel: b.level + 1)
        let lv = b.level + 1
        withBaseOn(id) {
            $0.level = lv
            $0.log.append(LS("第 {0} 天：升到 {1} 级", $1, lv))
        }
        news(LS("{0}升到 {1} 级", baseName(b), lv), .good)
        return true
    }

    mutating func refreshCandidates(_ id: Int) {
        guard let d = basesDef, let b = base(id) else { return }
        let used = Set(bases.compactMap { $0.boss?.name } + operatives.map(\.codename))
        var names = d.bossNames.filter { !used.contains($0) }
        if names.isEmpty { names = d.bossNames }
        let faithIDs = faiths.map(\.id)
        var out: [BaseBoss] = []
        for _ in 0..<d.candidateCount {
            let n = names.isEmpty ? LS("无名") : names.remove(at: state.rng.int(names.count))
            var c = BaseBoss(name: n, origin: "local",
                             business: 0.2 + state.rng.double() * 0.65,
                             stealth: 0.2 + state.rng.double() * 0.65,
                             network: 0.2 + state.rng.double() * 0.65,
                             ambition: 0.1 + state.rng.double() * 0.8,
                             loyalty: 40 + state.rng.double() * 30, since: state.dayInt)
            if !faithIDs.isEmpty && state.rng.chance(0.55) { c.faith = faithIDs[state.rng.int(faithIDs.count)] }
            out.append(c)
        }
        withBase(b.id) { $0.candidates = out }
    }

    func canHireBoss(_ id: Int) -> String? {
        guard let d = basesDef, let b = base(id) else { return LS("找不到基地") }
        if b.boss != nil { return LS("已经有头目了") }
        if state.cash < d.candidateCost { return LS("资金不够") }
        return nil
    }

    @discardableResult
    mutating func hireBoss(_ id: Int, candidate i: Int) -> Bool {
        guard canHireBoss(id) == nil, let d = basesDef, let b = base(id), let cs = b.candidates, cs.indices.contains(i) else { return false }
        state.cash -= d.candidateCost
        var boss = cs[i]
        boss.since = state.dayInt
        withBaseOn(id) {
            $0.boss = boss
            $0.candidates = nil
            $0.log.append(LS("第 {0} 天：请来当地的「{1}」当头目", $1, boss.name))
        }
        news(LS("「{0}」当上了{1}基地的头目", boss.name, b.city), .good)
        return true
    }

    @discardableResult
    mutating func promoteBoss(_ id: Int, operative oid: Int) -> Bool {
        guard let b = base(id), b.boss == nil, let o = operatives.first(where: { $0.id == oid && $0.status == .idle }) else { return false }
        let boss = bossFrom(o)
        state.operatives = operatives.filter { $0.id != oid }
        withBaseOn(id) {
            $0.boss = boss
            $0.candidates = nil
            $0.log.append(LS("第 {0} 天：代理人「{1}」升为头目", $1, boss.name))
        }
        news(LS("代理人「{0}」升为{1}基地的头目", o.codename, b.city), .good)
        return true
    }

    mutating func setBaseStance(_ id: Int, _ s: String) {
        guard let b = base(id), b.stance != s else { return }
        let n = basesDef?.stance(s).name ?? s
        withBaseOn(id) { $0.stance = s; $0.log.append(LS("第 {0} 天：改成「{1}」", $1, n)) }
    }

    mutating func setBaseCut(_ id: Int, _ c: String) {
        guard let b = base(id), b.cut != c else { return }
        let n = basesDef?.cut(c).name ?? c
        // 一下子多拿，头目心里会不舒服
        let hit = c == "high" ? -4.0 : 0
        withBaseOn(id) {
            $0.cut = c
            if hit != 0, $0.boss != nil { $0.boss!.loyalty = max(0, $0.boss!.loyalty + hit) }
            $0.log.append(LS("第 {0} 天：分成改成「{1}」", $1, n))
        }
    }

    func canBonus(_ id: Int) -> String? {
        guard let d = basesDef, let b = base(id), b.boss != nil else { return LS("还没有头目") }
        if let l = b.lastBonusDay, state.dayInt - l < d.bonusCooldown { return LS("{0} 天后才能再给", d.bonusCooldown - (state.dayInt - l)) }
        if state.cash < d.bonusCost { return LS("资金不够") }
        return nil
    }

    mutating func bonusBoss(_ id: Int) {
        guard canBonus(id) == nil, let d = basesDef else { return }
        state.cash -= d.bonusCost
        withBaseOn(id) {
            $0.boss!.loyalty = min(100, $0.boss!.loyalty + d.bonusLoyalty)
            $0.lastBonusDay = $1
            $0.log.append(LS("第 {0} 天：给头目发了红包", $1))
        }
    }

    mutating func fundBase(_ id: Int, _ amount: Double) {
        guard let d = basesDef, let b = base(id), amount > 0 else { return }
        let a = min(amount, state.cash, max(0, d.cap(b.level) - b.treasury))
        guard a > 0 else { return }
        state.cash -= a
        withBaseOn(id) { $0.treasury += a; $0.log.append(LS("第 {0} 天：你往金库放了 {1}", $1, Money.format(a))) }
    }

    /// 从金库拿钱：拿得多头目不高兴
    mutating func withdrawBase(_ id: Int) {
        guard let b = base(id), b.treasury > 1 else { return }
        let a = (b.treasury * 0.8).rounded()
        state.cash += a
        withBaseOn(id) {
            $0.treasury -= a
            if $0.boss != nil { $0.boss!.loyalty = max(0, $0.boss!.loyalty - 5) }
            $0.log.append(LS("第 {0} 天：你从金库拿走 {1}", $1, Money.format(a)))
        }
    }

    /// 换掉头目：忠诚低的人可能出去乱说
    mutating func dismissBoss(_ id: Int) {
        guard let b = base(id), let boss = b.boss else { return }
        if boss.loyalty < 40 && state.rng.chance(0.5) {
            addExposure(5)
            if let ci = idx(b.country) { state.countries[ci].alert = min(100, state.countries[ci].alert + 6) }
            news(LS("被换掉的「{0}」到处说你的坏话，{1}的警方听到了风声", boss.name, name(b.country)), .bad)
        } else {
            news(LS("「{0}」交出了{1}基地", boss.name, b.city), .info)
        }
        withBaseOn(id) {
            $0.boss = nil
            $0.log.append(LS("第 {0} 天：换掉了头目「{1}」", $1, boss.name))
        }
        refreshCandidates(id)
    }

    func canTurf(_ id: Int) -> String? {
        guard let b = base(id), b.boss != nil else { return LS("还没有头目") }
        if b.treasury < 20 { return LS("金库至少要有 {0}", Money.format(20)) }
        if turfTarget(b) == nil { return LS("附近没有对手的地盘") }
        return nil
    }

    /// 附近对手份额最大的地方
    func turfTarget(_ b: Base) -> (country: String, rival: String)? {
        var best: (String, String, Double)? = nil
        for c in baseReach(b) {
            for r in rivalsAlive where r.relation == .rival {
                let p = r.presence[c] ?? 0
                if p > 0.08, p > (best?.2 ?? 0) { best = (c, r.id, p) }
            }
        }
        return best.map { ($0.0, $0.1) }
    }

    /// 玩家下令抢地盘
    mutating func orderTurf(_ id: Int) {
        guard canTurf(id) == nil, let b = base(id), let t = turfTarget(b) else { return }
        withBase(id) { $0.treasury -= 20 }
        turfFight(id, country: t.country, rival: t.rival)
    }

    // MARK: 每天

    mutating func basesDaily() {
        guard let d = basesDef else { return }
        var w = baseWorld
        guard !w.bases.isEmpty || !rivalsAlive.isEmpty else { return }
        // 安全屋没了（被突袭），基地也就没了
        let houseIDs = Set(state.safehouses.map(\.id))
        let lost = w.bases.filter { !houseIDs.contains($0.houseID) }
        if !lost.isEmpty {
            w.bases.removeAll { !houseIDs.contains($0.houseID) }
            state.baseWorld = w
            for b in lost { news(LS("{0}的安全屋被端，基地也跟着没了{1}", b.city, b.treasury > 1 ? LS("，金库里的 {0} 被没收", Money.format(b.treasury)) : ""), .bad) }
        }
        let day = state.dayInt
        for b in bases {
            guard let boss = b.boss else { continue }
            let st = d.stance(b.stance)
            let cut = d.cut(b.cut)
            // 收入和分成
            let inc = baseIncome(b)
            let mine = inc * cut.share
            state.cash += mine
            state.totalRevenue += mine
            let room = max(0, d.cap(b.level) - b.treasury)
            let keep = min(room, inc - mine)
            // 金库满了，多出来的也交给你
            state.cash += (inc - mine) - keep
            // 忠诚
            var dl = cut.loyalty + 0.04 * Double(b.level) - 0.06 * boss.ambition
            if let f = boss.faith { dl += (favor(f) - 50) / 1500 }
            if b.treasury > d.cap(b.level) * 0.85 { dl -= 0.05 * boss.ambition }   // 钱多了心也大
            if rivalsIn(b.country).contains(where: { $0.relation == .rival }) { dl -= 0.03 * boss.ambition }
            // 热度
            let journalist = Double(contactCount(b, "journalist"))
            let alert = cstate(b.country)?.alert ?? 0
            let heatDelta = alert / 400 - st.heatDecay * (1 + 0.2 * journalist) * (0.6 + 0.6 * boss.stealth)
            // 官员人脉让当地警觉降一点
            let officials = Double(contactCount(b, "official"))
            if officials > 0, let ci = idx(b.country) { state.countries[ci].alert = max(0, state.countries[ci].alert - 0.04 * officials) }
            let ib = b.id
            withBase(ib) {
                $0.treasury += keep
                $0.earned += inc
                $0.paid += mine + (inc - mine - keep)
                $0.boss!.loyalty = min(100, max(0, $0.boss!.loyalty + dl))
                $0.heat = min(100, max(0, $0.heat + heatDelta))
            }
            // 行动
            if day - b.lastActDay >= st.actEvery { baseAct(ib) }
            // 风险
            guard let nb = base(ib), let nboss = nb.boss else { continue }
            if nboss.loyalty < 35 && nboss.warned != true {
                withBase(ib) { $0.boss!.warned = true }
                news(LS("「{0}」最近不太听话，{1}基地交上来的账越来越含糊", nboss.name, nb.city), .warn)
            }
            if nboss.loyalty < d.defectLoyalty, state.rng.chance((d.defectLoyalty - nboss.loyalty) / 500 * (0.5 + nboss.ambition)) {
                bossDefects(ib); continue
            }
            if state.rng.chance(baseArrestChance(nb)) { bossArrested(ib) }
        }
        rivalBasesDaily()
    }

    /// 头目自己做一件事：扩张、结交人脉或者躲一躲
    mutating func baseAct(_ id: Int) {
        guard let d = basesDef, let b = base(id), let boss = b.boss else { return }
        let st = d.stance(b.stance)
        withBaseOn(id) { $0.lastActDay = $1 }
        let maxC = d.maxContacts(b.level)
        let wantContact = b.contacts.count < maxC && b.treasury >= d.contactCost && (state.rng.chance(0.35 + 0.3 * boss.network) || b.stance == "stealth")
        if b.stance == "stealth" && !wantContact {
            withBaseOn(id) { $0.log.append(LS("第 {0} 天：「{1}」按兵不动", $1, boss.name)) }
            trimBaseLog(id); return
        }
        if wantContact {
            let kinds = d.contactKinds.map(\.id)
            // 先补缺的
            let missing = kinds.filter { k in !b.contacts.contains { $0.kind == k } }
            let k = (missing.isEmpty ? kinds : missing)[state.rng.int((missing.isEmpty ? kinds : missing).count)]
            let reach = baseReach(b)
            let c = reach[state.rng.int(reach.count)]
            let kd = d.contact(k)
            let cn = name(c)
            let ct = BaseContact(id: state.nextID, kind: k, name: kd?.name ?? k, country: c,
                                 strength: min(1, 0.3 + 0.5 * boss.network + state.rng.double() * 0.2), since: state.dayInt)
            state.nextID += 1
            withBaseOn(id) {
                $0.treasury -= d.contactCost
                $0.contacts.append(ct)
                $0.heat = min(100, $0.heat + st.heatPerAct * 0.4)
                $0.log.append(LS("第 {0} 天：在{1}结交了一位{2}", $1, cn, ct.name))
            }
            trimBaseLog(id); return
        }
        // 扩张
        guard b.treasury >= d.expandCost else {
            withBaseOn(id) { $0.log.append(LS("第 {0} 天：金库不够，没法扩张", $1)) }
            trimBaseLog(id); return
        }
        let reach = baseReach(b)
        let targets = reach.filter { (cstate($0)?.penetration ?? 1) < 0.6 }
        guard !targets.isEmpty else { return }
        // 渗透低、离得近的优先
        let weights = targets.map { ($0, $0 == b.country ? 2.0 : 1.0 - (cstate($0)?.penetration ?? 0)) }
        let target = state.rng.weighted(weights) ?? b.country
        // 对手在这里有地盘，可能打起来
        if b.stance == "expand" || state.rng.chance(0.5),
           let r = rivalsAlive.first(where: { $0.relation == .rival && ($0.presence[target] ?? 0) > 0.08 }),
           state.rng.chance(d.turfChance + (rivalBases(in: target).isEmpty ? 0 : 0.15)) {
            withBase(id) { $0.treasury -= d.expandCost }
            turfFight(id, country: target, rival: r.id)
            return
        }
        let fixer = Double(contactCount(b, "fixer"))
        let tn = name(target)
        let gain = d.expandPen * (0.6 + boss.business) * (1 + 0.25 * fixer)
        if let ci = idx(target) {
            let before = state.countries[ci].penetration
            state.countries[ci].penetration = min(0.9, max(before, 0.01) + gain)
            state.influence += 0.5
        }
        withBaseOn(id) {
            $0.treasury -= d.expandCost
            $0.expanded[target, default: 0] += gain
            $0.heat = min(100, $0.heat + st.heatPerAct)
            $0.log.append(LS("第 {0} 天：「{1}」在{2}铺开了生意", $1, boss.name, tn))
        }
        trimBaseLog(id)
    }

    mutating func turfFight(_ id: Int, country: String, rival rid: String) {
        guard let b = base(id), let boss = b.boss, let r = rival(rid) else { return }
        let insider = Double(contactCount(b, "insider"))
        let mine = Double(b.level) * 0.4 + boss.network + 0.3 * boss.business + 0.3 * insider + state.rng.double()
        let rb = rivalBases(in: country).filter { $0.rival == rid }.map(\.level).max() ?? 0
        let theirs = Double(rb) * 0.45 + Double(r.level ?? 3) * 0.2 + (r.presence[country] ?? 0) * 2 + state.rng.double()
        let place = name(country)
        if mine >= theirs {
            if var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == rid }) {
                rs[i].presence[country] = max(0, (rs[i].presence[country] ?? 0) * 0.8 - 0.02)
                rs[i].grudge = min(100, rs[i].grudge + 6)
                state.rivals = rs
            }
            if let ci = idx(country) { state.countries[ci].penetration = min(0.9, state.countries[ci].penetration + 0.03) }
            var w = baseWorld; w.turfWon += 1; state.baseWorld = w
            withBaseOn(id) {
                $0.heat = min(100, $0.heat + 6)
                $0.boss!.loyalty = min(100, $0.boss!.loyalty + 3)
                $0.log.append(LS("第 {0} 天：在{1}和{2}抢地盘，赢了", $1, place, r.short))
            }
            news(LS("{0}基地的「{1}」在{2}从{3}手里抢下一块地盘", b.city, boss.name, place, r.name), .good)
        } else {
            var w = baseWorld; w.turfLost += 1; state.baseWorld = w
            let lostContact = b.contacts.isEmpty || !state.rng.chance(0.4) ? nil : b.contacts[state.rng.int(b.contacts.count)]
            withBaseOn(id) {
                $0.treasury *= 0.7
                $0.heat = min(100, $0.heat + 12)
                if let c = lostContact { $0.contacts.removeAll { $0.id == c.id } }
                $0.log.append(LS("第 {0} 天：在{1}和{2}抢地盘，输了{3}", $1, place, r.short, lostContact.map { LS("，丢了一位{0}", $0.name) } ?? ""))
            }
            if let ci = idx(country) { state.countries[ci].alert = min(100, state.countries[ci].alert + 4) }
            news(LS("{0}基地在{1}和{2}起了冲突，吃了亏", b.city, place, r.name), .bad)
        }
        trimBaseLog(id)
    }

    mutating func bossArrested(_ id: Int) {
        guard let b = base(id), let boss = b.boss else { return }
        // 被抓的头目可能供出人脉
        var exposed: [BaseContact] = []
        let police = Double(contactCount(b, "police"))
        for c in b.contacts where state.rng.chance(max(0.15, 0.55 - 0.1 * police)) { exposed.append(c) }
        let talks = boss.loyalty < 50 && state.rng.chance(0.6 - boss.loyalty / 100)
        if let ci = idx(b.country) {
            state.countries[ci].alert = min(100, state.countries[ci].alert + 10)
            state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.03)
        }
        state.enforcement += 1.5
        if talks { addExposure(8) }
        var w = baseWorld; w.arrested += 1; state.baseWorld = w
        let ex = Set(exposed.map(\.id))
        withBaseOn(id) {
            $0.boss = nil
            $0.treasury *= 0.5
            $0.heat = 30
            $0.contacts.removeAll { ex.contains($0.id) }
            $0.log.append(LS("第 {0} 天：头目「{1}」被抓{2}", $1, boss.name, exposed.isEmpty ? "" : LS("，{0} 位人脉暴露", exposed.count)))
        }
        refreshCandidates(id)
        news(LS("{0}警方抓走了{1}基地的头目「{2}」{3}{4}", name(b.country), b.city, boss.name, exposed.isEmpty ? "" : LS("，{0} 位人脉跟着暴露", exposed.count), talks ? LS("。他开口了，灯塔的身份更危险") : ""), .bad)
    }

    mutating func bossDefects(_ id: Int) {
        guard let b = base(id), let boss = b.boss else { return }
        // 投奔当地最强的对手，或者自立门户；基地和安全屋都带走
        let to = rivalsAlive.filter { $0.relation == .rival }.max { ($0.presence[b.country] ?? 0) < ($1.presence[b.country] ?? 0) }
        var w = baseWorld
        w.bases.removeAll { $0.id == id }
        w.defected += 1
        if let r = to {
            w.rivalBases.append(RivalBase(id: state.nextID, rival: r.id, country: b.country, city: b.city, point: b.point,
                                          level: max(1, b.level - 1), boss: boss.name, stance: "expand", founded: state.dayInt))
            state.nextID += 1
        }
        state.baseWorld = w
        if let r = to, var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == r.id }) {
            rs[i].presence[b.country] = min(1, (rs[i].presence[b.country] ?? 0) + 0.06 + 0.02 * Double(b.level))
            rs[i].cash += b.treasury
            state.rivals = rs
        }
        let wasHere = state.agent.houseID == b.houseID
        state.safehouses.removeAll { $0.id == b.houseID }
        if wasHere {
            state.agent.houseID = state.safehouses.first?.id
            if let n = state.safehouses.first { state.agent.location = n.country }
        }
        addExposure(boss.loyalty < 10 ? 10 : 5)
        let dest = to.map { LS("投奔了{0}", $0.name) } ?? LS("自立门户")
        news(LS("「{0}」带着{1}基地和金库里的 {2} {3}", boss.name, b.city, Money.format(b.treasury), dest), .bad)
    }

    mutating func rivalBasesDaily() {
        guard let d = basesDef else { return }
        var w = baseWorld
        let day = state.dayInt
        // 建新基地
        if day - w.lastRivalBuild >= d.rivalEvery / max(1, rivalsAlive.count) + 2 {
            w.lastRivalBuild = day
            let cands = rivalsAlive.filter { r in w.rivalBases.filter { $0.rival == r.id }.count < d.rivalMax }
            if !cands.isEmpty {
                let r = cands[state.rng.int(cands.count)]
                let taken = Set(w.rivalBases.filter { $0.rival == r.id }.map(\.country))
                if let c = r.presence.filter({ $0.value >= 0.12 && !taken.contains($0.key) }).max(by: { $0.value < $1.value })?.key,
                   let dc = def(c) {
                    let cities = landingCities(c)
                    let pl = cities.isEmpty ? nil : cities[state.rng.int(cities.count)]
                    let names = d.bossNames
                    let rb = RivalBase(id: state.nextID, rival: r.id, country: c, city: pl?.name ?? dc.name,
                                       point: pl?.point ?? dc.labelPoint, boss: names[state.rng.int(names.count)],
                                       stance: r.personality == "cautious" ? "stealth" : r.personality == "aggressive" ? "expand" : "steady",
                                       founded: day)
                    state.nextID += 1
                    w.rivalBases.append(rb)
                    if rivalsIn(c).count > 0 || (cstate(c)?.penetration ?? 0) > 0.05 {
                        news(LS("{0}在{1}立了一个基地", r.name, rb.city), .warn)
                    }
                }
            }
        }
        // 升级、扩张、被端
        let aliveIDs = Set(rivalsAlive.map(\.id))
        w.rivalBases.removeAll { !aliveIDs.contains($0.rival) }
        var rs = state.rivals ?? []
        var removed: [RivalBase] = []
        for i in w.rivalBases.indices {
            let rb = w.rivalBases[i]
            if (day - rb.founded) > 0, (day - rb.founded) % 40 == 0, rb.level < 4 { w.rivalBases[i].level += 1 }
            guard let ri = rs.firstIndex(where: { $0.id == rb.rival }) else { continue }
            let g = d.rivalGrowth * Double(rb.level) * (rb.stance == "expand" ? 1.3 : rb.stance == "stealth" ? 0.7 : 1)
            // 份额到四成五以后基地就帮不上多少了
            if (rs[ri].presence[rb.country] ?? 0) < 0.45 { rs[ri].presence[rb.country] = (rs[ri].presence[rb.country] ?? 0) + g }
            if let nb = def(rb.country)?.neighbors, !nb.isEmpty, state.rng.chance(0.3) {
                let n = nb[state.rng.int(nb.count)]
                let pn = rs[ri].presence[n] ?? 0
                if pn > 0.01 && pn < 0.45 { rs[ri].presence[n] = pn + g * 0.5 }
            }
            // 对手被盯得紧时基地可能被端
            let risk = max(0, rs[ri].heat - 55) / 3000 * (rb.stance == "stealth" ? 0.5 : 1)
            if state.rng.chance(risk) { removed.append(rb) }
        }
        state.rivals = rs
        let gone = Set(removed.map(\.id))
        w.rivalBases.removeAll { gone.contains($0.id) }
        state.baseWorld = w
        for rb in removed { news(LS("警方端掉了{0}在{1}的基地", rival(rb.rival)?.name ?? LS("对手"), rb.city), .info) }
    }

    // MARK: 读档检查（1.13）

    /// 读档时把基地数据理一遍：安全屋已经没了的基地、重复的编号、已经出局的对手的基地都去掉，
    /// 坐标和数字不是数的拉回正常值，日志只留最近 30 条
    mutating func repairLoadedState() {
        guard var w = state.baseWorld else { return }
        func ok(_ x: Double, _ fallback: Double = 0) -> Double { x.isFinite ? x : fallback }
        func fix(_ p: GeoPoint, _ country: String) -> GeoPoint {
            if p.lat.isFinite, p.lon.isFinite, abs(p.lat) <= 90, abs(p.lon) <= 180 { return p }
            return def(country)?.labelPoint ?? GeoPoint(lat: 0, lon: 0)
        }
        let houses = Set(state.safehouses.map(\.id))
        var ids = Set<Int>(), hs = Set<Int>()
        w.bases = w.bases.filter { houses.contains($0.houseID) && ids.insert($0.id).inserted && hs.insert($0.houseID).inserted }
        for i in w.bases.indices {
            w.bases[i].point = fix(w.bases[i].point, w.bases[i].country)
            w.bases[i].treasury = max(0, ok(w.bases[i].treasury))
            w.bases[i].heat = min(100, max(0, ok(w.bases[i].heat)))
            w.bases[i].level = min(5, max(1, w.bases[i].level))
            if w.bases[i].log.count > 30 { w.bases[i].log.removeFirst(w.bases[i].log.count - 30) }
            for (k, v) in w.bases[i].expanded where !v.isFinite { w.bases[i].expanded[k] = 0 }
            if var b = w.bases[i].boss {
                b.loyalty = min(100, max(0, ok(b.loyalty, 50)))
                w.bases[i].boss = b
            }
        }
        let alive = Set((state.rivals ?? []).map(\.id))
        var rids = Set<Int>()
        w.rivalBases = w.rivalBases.filter { alive.contains($0.rival) && rids.insert($0.id).inserted }
        for i in w.rivalBases.indices {
            w.rivalBases[i].point = fix(w.rivalBases[i].point, w.rivalBases[i].country)
            w.rivalBases[i].level = min(4, max(1, w.rivalBases[i].level))
        }
        state.baseWorld = w
    }

    // MARK: 小工具

    mutating func withBase(_ id: Int, _ f: (inout Base) -> Void) {
        var w = baseWorld
        guard let i = w.bases.firstIndex(where: { $0.id == id }) else { return }
        f(&w.bases[i])
        state.baseWorld = w
    }

    mutating func withBaseOn(_ id: Int, _ f: (inout Base, Int) -> Void) {
        let day = state.dayInt
        withBase(id) { f(&$0, day) }
    }

    mutating func trimBaseLog(_ id: Int) {
        withBase(id) { if $0.log.count > 30 { $0.log.removeFirst($0.log.count - 30) } }
    }

    /// 基地估值，算进身价
    var basesValue: Double { bases.reduce(0) { $0 + $1.treasury + Double($1.level) * 20 } }

    /// 地图签名：基地或对手基地变了才重画
    var baseMapSig: String {
        bases.map { "\($0.id):\($0.level):\($0.boss == nil ? 0 : 1)" }.joined(separator: ",") + "|" +
        rivalBases.map { "\($0.id):\($0.level)" }.joined(separator: ",")
    }

    // MARK: AI 经营

    mutating func autoManageBases() {
        guard let d = basesDef else { return }
        // 有钱就把最大的安全屋改成基地
        if bases.count < baseCap, state.dayInt > 60, state.cash > d.cost(toLevel: 1) * 4 {
            let cands = state.safehouses.filter { base(house: $0.id) == nil }
                .sorted { (cstate($0.country)?.penetration ?? 0) > (cstate($1.country)?.penetration ?? 0) }
            if let h = cands.first { makeBase(house: h.id) }
        }
        for b in bases {
            if b.boss == nil {
                if let o = promotable(for: b).max(by: { $0.skill < $1.skill }), o.skill > 0.6 { promoteBoss(b.id, operative: o.id) }
                else if let cs = b.candidates, !cs.isEmpty {
                    let best = cs.indices.max { (cs[$0].business + cs[$0].stealth + cs[$0].network - cs[$0].ambition) < (cs[$1].business + cs[$1].stealth + cs[$1].network - cs[$1].ambition) } ?? 0
                    hireBoss(b.id, candidate: best)
                } else { refreshCandidates(b.id) }
                continue
            }
            guard let boss = base(b.id)?.boss else { continue }
            // 热度高就潜伏，低了就扩张
            let s = b.heat > 40 || state.enforcement > 45 ? "stealth" : b.heat < 25 && boss.loyalty > 45 && state.enforcement < 30 ? "expand" : "steady"
            setBaseStance(b.id, s)
            setBaseCut(b.id, boss.loyalty < 40 ? "low" : boss.loyalty > 70 ? "high" : "normal")
            if boss.loyalty < 40, canBonus(b.id) == nil { bonusBoss(b.id) }
            if canUpgradeBase(b.id) == nil, state.cash > d.cost(toLevel: b.level + 1) * 3 { upgradeBase(b.id) }
            if b.treasury < d.expandCost, state.cash > 60 { fundBase(b.id, 20) }
        }
    }
}

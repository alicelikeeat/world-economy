import Foundation

// MARK: - 1.6 扩展：关税分层、腐败、护航、战区、地方势力、政府合作、违禁品与全球通缉、外星贸易、成就
// 纯逻辑，界面只读这里的查询，调用这里的操作。

struct WarZone: Codable, Hashable, Identifiable {
    var id: Int
    var country: String
    var title: String
    var endsDay: Int
}

struct TimedDeal: Codable, Hashable {
    var name: String
    var endsDay: Int
}

/// 1.6 的统计，用来判定成就
struct ExpansionStats: Codable, Hashable {
    var taxSaved: Double = 0
    var warDeliveries = 0
    var laundered: Double = 0
    var shortProfit: Double = 0
    var takeovers = 0
    var bigEscapes = 0
    var specialOps = 0
    var dealsSigned: Set<String> = []
    var identitiesUsed: Set<String> = []
    var everBurned = false
    var everSmuggled = false
    var maxHunt = 0
    var wantedDays = 0
    var piracyLosses = 0
    var bribes = 0
}

struct ExpansionState: Codable, Hashable {
    var bribes: [String: Int] = [:]             // 国家 → 海关打点到哪天
    var powers: [String: TimedDeal] = [:]       // 国家 → 地方势力的保护
    var deals: [String: TimedDeal] = [:]        // 国家 → 政府部门合作
    var wars: [WarZone] = []
    var wanted = false
    var wantedSince: Int? = nil
    var touchedContraband = false
    var alienContact = false
    var alienShipDay: Int? = nil                // 货船回来的日子
    var alienTrades = 0
    var boons: [String] = []
    var startOptions: [String] = []
    var earned: [String] = []                   // 这局拿到的成就
    var fresh: [String] = []                    // 还没弹提示的成就
    var stats = ExpansionStats()
}

extension GameState {
    /// 1.6 的状态（旧存档没有，用到时自动建一个）
    var ex: ExpansionState {
        get { expansion ?? ExpansionState() }
        set { expansion = newValue }
    }
}

/// 送一批货要交的各种钱（都是占货值的比例）
struct TaxBreakdown {
    var national: Double
    var province: Double
    var city: Double
    var road: Double
    var canal: Double
    var airport: Double
    var informal: Double
    var tariffTotal: Double { national + province + city }
    var feesTotal: Double { road + canal + airport }
}

extension GameEngine {

    var exDef: ExpansionConfig { cfg.expansion }
    var ex: ExpansionState { state.ex }

    // MARK: 关税分层

    /// 稳定的伪随机数（0…1），同一个国家每局都一样
    func stableHash(_ s: String, salt: UInt64) -> Double {
        var h: UInt64 = 1469598103934665603 ^ salt
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        h ^= h >> 29
        return Double(h % 10_000) / 10_000
    }

    func isFreePort(_ id: String) -> Bool { exDef.tiers.freePorts.contains(id) }

    /// 省税（州税）率，小数
    func provinceTax(_ id: String) -> Double {
        if isFreePort(id) { return 0 }
        let t = exDef.tiers
        var r = t.provinceBase + t.provinceSpread * stableHash(id, salt: 11)
        if t.federal.contains(id) { r += t.federalProvinceBonus }
        return r
    }

    /// 市税（口岸城市的附加税）率，小数
    func cityTax(_ id: String) -> Double {
        if isFreePort(id) { return 0 }
        let t = exDef.tiers
        return t.cityBase + t.citySpread * stableHash(id, salt: 23)
    }

    /// 腐败程度 0（清廉）…1（腐败）
    func corruption(_ id: String) -> Double {
        if let s = exDef.corruption.scores[id] { return s }
        guard let i = idx(id) else { return 0.5 }
        let g = state.econ[i].gdpPerCapita
        return min(0.9, max(0.1, 0.85 - 0.14 * log10(max(1, g / 500))))
    }

    func corruptionLabel(_ id: String) -> String {
        let c = corruption(id)
        return c >= 0.7 ? LS("极度腐败") : c >= 0.5 ? LS("腐败") : c >= 0.3 ? LS("一般") : LS("清廉")
    }

    /// 一批货的税费明细
    func taxBreakdown(origin: String, dest: String, mode: TransportMode, good: GoodDef, lengthKm: Double, transit: [String], chokepoints: [String]) -> TaxBreakdown {
        let mult = max(0.5, good.tariffMult)
        var national = min(0.9, tariff(from: origin, to: dest) * good.tariffMult / 100)
        if isFreePort(dest) { national *= 0.5 }
        var province = provinceTax(dest) * mult
        var city = cityTax(dest) * mult
        if let d = ex.deals[dest], d.endsDay > state.dayInt {
            let k = 1 - exDef.govDeal.taxCut
            national *= k; province *= k; city *= k
        }
        let t = exDef.tiers
        let road = mode == .land ? t.roadFeePerTransit * Double(transit.count) + t.roadFeePer1000Km * lengthKm / 1000 : 0
        let canal = mode == .sea ? chokepoints.reduce(0) { $0 + (t.canalFees[$1] ?? 0) } : 0
        let airport = mode == .air ? t.airportFee : 0
        let informal = exDef.corruption.informalFee * corruption(dest)
        return TaxBreakdown(national: national, province: province, city: city, road: road, canal: canal, airport: airport, informal: informal)
    }

    // MARK: 损失：海盗和战火

    func isWarZone(_ id: String) -> Bool { ex.wars.contains { $0.country == id } }
    func war(in id: String) -> WarZone? { ex.wars.first { $0.country == id } }

    func hasPower(_ id: String) -> Bool { (ex.powers[id]?.endsDay ?? -1) > state.dayInt }
    func hasDeal(_ id: String) -> Bool { (ex.deals[id]?.endsDay ?? -1) > state.dayInt }
    func hasBribe(_ id: String) -> Bool { (ex.bribes[id] ?? -1) > state.dayInt }

    /// 海盗劫货的概率（不算护航）
    func piracyChance(mode: TransportMode, origin: String, dest: String, chokepoints: [String]) -> Double {
        guard mode == .sea else { return 0 }
        let p = exDef.piracy
        var c = chokepoints.reduce(0) { $0 + (p.chokepoints[$1] ?? 0) }
        for id in [origin, dest] { if let r = def(id)?.region { c += p.regions[r] ?? 0 } }
        return min(0.5, c)
    }

    /// 战火让货丢掉的概率（不算护航）
    func warLossChance(origin: String, dest: String, transit: [String]) -> Double {
        let n = ([origin, dest] + transit).filter { isWarZone($0) }.count
        return min(0.6, Double(n) * exDef.warZone.lossChance)
    }

    func lossChance(mode: TransportMode, origin: String, dest: String, transit: [String], chokepoints: [String], escort: String?) -> Double {
        var p = piracyChance(mode: mode, origin: origin, dest: dest, chokepoints: chokepoints) + warLossChance(origin: origin, dest: dest, transit: transit)
        if let e = exDef.escort(escort), e.modes.contains(mode) { p *= 1 - e.lossCut }
        if hasPower(dest) { p *= 1 - exDef.localPower.lossCut }
        return min(0.8, max(0, p))
    }

    /// 海关打点、地方势力、腐败、战乱对查扣率的影响
    func expansionSeizureFactor(_ id: String) -> Double {
        var f = 1 - exDef.corruption.seizureCut * corruption(id)
        if hasBribe(id) { f *= 1 - exDef.corruption.bribeSeizure }
        if hasPower(id) { f *= 1 - exDef.localPower.seizureCut }
        if isWarZone(id) { f *= exDef.warZone.seizureMult }
        return max(0.2, f)
    }

    /// 1.6 加在升级效果上的部分：外星科技
    func expansionEffect(_ key: String) -> Double {
        guard let ex = state.expansion, !ex.boons.isEmpty else { return 0 }
        return ex.boons.reduce(0) { s, id in
            guard let b = exDef.boon(id), b.effect == key else { return s }
            return s + b.value
        }
    }

    func escortOptions(_ mode: TransportMode) -> [EscortDef] { exDef.escorts.filter { $0.modes.contains(mode) } }

    @discardableResult
    mutating func setEscort(_ routeID: Int, _ escort: String?) -> Bool {
        guard let i = state.routes.firstIndex(where: { $0.id == routeID }) else { return false }
        if let e = exDef.escort(escort), !e.modes.contains(state.routes[i].mode) { return false }
        state.routes[i].escort = escort
        return true
    }

    // MARK: 腐败：打点海关

    func bribeCost(_ id: String) -> Double {
        let base = exDef.corruption.bribeBase
        let size = idx(id).map { max(0.6, min(2.5, 0.8 + 0.25 * log10(max(1e9, state.econ[$0].gdp) / 1e11))) } ?? 1
        return (base * size * (1.4 - corruption(id))).rounded()
    }

    func stingChance(_ id: String) -> Double {
        var p = exDef.corruption.stingMax * (1 - corruption(id))
        if !idleOperatives(in: id, "charm").isEmpty { p *= 0.5 }
        return p
    }

    func canBribe(_ id: String) -> String? {
        if state.outcome.isOver { return LS("这局已经结束了") }
        if hasBribe(id) { return LS("已经打点过了") }
        guard let c = cstate(id), c.penetration > 0.01 else { return LS("你的生意还没进这里") }
        if state.cash < bribeCost(id) { return LS("资金不够，要 {0}", Money.format(bribeCost(id))) }
        return nil
    }

    /// 打点海关：成功则一段时间走私更难被查；清廉国家可能是钓鱼执法
    @discardableResult
    mutating func bribe(_ id: String) -> Bool {
        guard canBribe(id) == nil, let ci = idx(id) else { return false }
        let cost = bribeCost(id)
        state.cash -= cost
        if state.rng.chance(stingChance(id)) {
            let d = exDef.corruption
            state.enforcement = min(100, state.enforcement + d.stingEnforcement * difficulty.enforcementScale)
            state.countries[ci].alert = min(100, state.countries[ci].alert + d.stingAlert)
            bumpOversight(ci, .customs, 0.8)
            addExposure(10)
            news(LS("{0}的海关官员收下了钱，转身交给了反腐调查组。这是一次钓鱼执法", name(id)), .bad)
            return false
        }
        state.ex.bribes[id] = state.dayInt + exDef.corruption.bribeDays
        state.ex.stats.bribes += 1
        news(LS("{0}码头的几位关员收了好处，接下来 {1} 天会对你的货睁一只眼闭一只眼", name(id), exDef.corruption.bribeDays), .info)
        return true
    }

    // MARK: 地方势力

    func powerName(_ id: String) -> String {
        let names = exDef.localPower.names
        guard !names.isEmpty else { return LS("地方势力") }
        return name(id) + names[Int(stableHash(id, salt: 37) * Double(names.count)) % names.count]
    }

    func powerCost(_ id: String) -> Double {
        (exDef.localPower.cost * (0.7 + corruption(id) * 0.6)).rounded()
    }

    func canHirePower(_ id: String) -> String? {
        if state.outcome.isOver { return LS("这局已经结束了") }
        if hasPower(id) { return LS("已经在受保护了") }
        let here = (cstate(id)?.penetration ?? 0) > 0.03 || safehouse(in: id) != nil
        if !here { return LS("要在这里有生意或安全屋，才谈得上话") }
        if state.cash < powerCost(id) { return LS("资金不够，要 {0}", Money.format(powerCost(id))) }
        return nil
    }

    @discardableResult
    mutating func hirePower(_ id: String) -> Bool {
        guard canHirePower(id) == nil else { return false }
        state.cash -= powerCost(id)
        let n = powerName(id)
        state.ex.powers[id] = TimedDeal(name: n, endsDay: state.dayInt + exDef.localPower.days)
        news(LS("{0}收下了你的保护费：码头、仓库和街口，接下来 {1} 天都有人照应", n, exDef.localPower.days), .info)
        return true
    }

    // MARK: 政府合作

    func dealAgency(_ id: String) -> String {
        let a = exDef.govDeal.agencies
        guard !a.isEmpty else { return LS("政府部门") }
        return name(id) + a[Int(stableHash(id, salt: 53) * Double(a.count)) % a.count]
    }

    func canSignDeal(_ id: String) -> String? {
        if state.outcome.isOver { return LS("这局已经结束了") }
        if hasDeal(id) { return LS("合作还在进行中") }
        guard let c = cstate(id), c.penetration > 0.05 else { return LS("要先在这里做出一点生意") }
        if c.alert >= 60 { return LS("当地政府正在严查，谈不了合作") }
        if c.smuggleShare > exDef.govDeal.maxSmuggleShare { return LS("你在这里走私太多，官方不敢跟你合作") }
        if ex.wanted { return LS("你正被全球通缉，没有政府敢碰你") }
        if state.cash < exDef.govDeal.cost { return LS("资金不够，要 {0}", Money.format(exDef.govDeal.cost)) }
        if state.influence < exDef.govDeal.influence { return LS("影响力不够，要 {0}", Int(exDef.govDeal.influence)) }
        return nil
    }

    @discardableResult
    mutating func signDeal(_ id: String) -> Bool {
        guard canSignDeal(id) == nil else { return false }
        state.cash -= exDef.govDeal.cost
        state.influence -= exDef.govDeal.influence
        let a = dealAgency(id)
        state.ex.deals[id] = TimedDeal(name: a, endsDay: state.dayInt + exDef.govDeal.days)
        state.ex.stats.dealsSigned.insert(id)
        news(LS("你和{0}签了合作：合规货物的关税减半，生意扩张更快", a), .good)
        return true
    }

    // MARK: 违禁品

    var contrabandGood: GoodDef? { cfg.good(exDef.contraband.goodID) }
    var contrabandUnlocked: Bool { state.unlockedGoods.contains(exDef.contraband.goodID) }

    func canUnlockContraband() -> String? {
        if contrabandUnlocked { return LS("已经解锁") }
        if !smugglingAllowed { return LS("你选了全面合规，不能碰违禁品") }
        if state.influence < exDef.contraband.unlockInfluence { return LS("影响力不够，要 {0}", Int(exDef.contraband.unlockInfluence)) }
        return nil
    }

    @discardableResult
    mutating func unlockContraband() -> Bool {
        guard canUnlockContraband() == nil else { return false }
        state.influence -= exDef.contraband.unlockInfluence
        state.unlockedGoods.insert(exDef.contraband.goodID)
        news(LS("你打开了一扇不该打开的门。违禁品的利润极高，但一旦失手，全世界都会追你"), .warn)
        return true
    }

    var wantedDays: Int { ex.wantedSince.map { state.dayInt - $0 } ?? 0 }

    /// 违禁品被查：全球通缉
    mutating func contrabandSeized(_ ci: Int) {
        let d = exDef.contraband
        state.enforcement = min(100, state.enforcement + d.seizureEnforcement * difficulty.enforcementScale)
        for i in state.countries.indices where state.countries[i].penetration > 0.01 {
            state.countries[i].alert = min(100, state.countries[i].alert + d.alertAll)
        }
        bumpOversight(ci, .police, 1)
        bumpOversight(ci, .intel, 1)
        gainReputation(-d.reputationLoss * 2)
        if !ex.wanted {
            state.ex.wanted = true
            state.ex.wantedSince = state.dayInt
            news(LS("国际刑警组织对灯塔发出红色通缉令。从今天起，全世界都在找你"), .bad)
        } else {
            state.ex.wantedSince = state.dayInt
            news(LS("又一批违禁品在{0}被截获，通缉令的期限重新算起", world.countries[ci].name), .bad)
        }
    }

    /// 违禁品送达：钱到手了，当地付出代价
    mutating func contrabandDelivered(_ ci: Int) {
        let d = exDef.contraband
        let id = world.countries[ci].id
        state.enforcement = min(100, state.enforcement + d.deliveryEnforcement * difficulty.enforcementScale)
        state.countries[ci].alert = min(100, state.countries[ci].alert + 4)
        gainReputation(-d.reputationLoss)
        if !state.effects.contains(where: { $0.kind == "countryDemand" && $0.target == id && $0.title.hasPrefix(LS("毒品")) }) {
            state.effects.append(ActiveEffect(id: state.nextID, kind: "countryDemand", endsDay: Double(state.dayInt + d.harmDays),
                                              target: id, value: d.economyHarm, title: LS("毒品泛滥：{0}", world.countries[ci].name)))
            state.nextID += 1
            news(LS("{0}的街头开始出现你的货。社区在崩坏，当地经济被拖累", world.countries[ci].name), .bad)
        }
    }

    // MARK: 外星贸易

    var alienPoint: GeoPoint { exDef.alien.point }
    var alienShipLeft: Int? { ex.alienShipDay.map { max(0, $0 - state.dayInt) } }

    func canShipAlien() -> String? {
        if !ex.alienContact { return LS("还没收到信号") }
        if ex.alienShipDay != nil { return LS("货船还在路上") }
        if state.cash < exDef.alien.shipCost { return LS("资金不够，要 {0}", Money.format(exDef.alien.shipCost)) }
        return nil
    }

    @discardableResult
    mutating func shipAlien() -> Bool {
        guard canShipAlien() == nil else { return false }
        state.cash -= exDef.alien.shipCost
        state.ex.alienShipDay = state.dayInt + exDef.alien.shipDays
        news(LS("一艘没有登记的货船驶向南太平洋深处的{0}", exDef.alien.stationName), .info)
        return true
    }

    // MARK: 每日

    mutating func expansionDaily() {
        let day = state.dayInt
        var x = state.ex

        // 到期
        x.bribes = x.bribes.filter { $0.value > day }
        for (c, p) in x.powers where p.endsDay <= day { news(LS("{0}的保护期到了", p.name), .info); x.powers[c] = nil }
        for (c, d) in x.deals where d.endsDay <= day { news(LS("和{0}的合作到期了", d.name), .info); x.deals[c] = nil }
        for w in x.wars where w.endsDay <= day { news(LS("{0}的战火平息了，贸易慢慢恢复", name(w.country)), .good) }
        x.wars.removeAll { $0.endsDay <= day }
        state.expansion = x

        // 新战区
        let wz = exDef.warZone
        if day >= wz.minDay && ex.wars.count < wz.maxActive && state.rng.chance(wz.chancePerDay * difficulty.eventScale) {
            let cands: [(Int, Double)] = world.countries.indices.compactMap { i in
                let id = world.countries[i].id
                guard !isWarZone(id), id != state.hq else { return nil }
                let poor = max(0.2, 2.4 - log10(max(500, state.econ[i].gdpPerCapita)) / 2)
                return (i, poor * (0.5 + corruption(id)) * (state.countries[i].penetration > 0 ? 2 : 1))
            }
            if let i = state.rng.weighted(cands) {
                let id = world.countries[i].id
                let t = wz.names.isEmpty ? LS("爆发冲突") : wz.names[state.rng.int(wz.names.count)]
                let len = wz.minDays + state.rng.int(max(1, wz.maxDays - wz.minDays))
                state.ex.wars.append(WarZone(id: state.nextID, country: id, title: "\(world.countries[i].name)\(t)", endsDay: day + len))
                state.nextID += 1
                news(LS("{0}{1}。物价飞涨，海关瘫痪，进出的货随时可能毁于战火", world.countries[i].name, t), .warn)
            }
        }

        // 地方势力被曝光
        let lp = exDef.localPower
        for (c, p) in ex.powers {
            guard let ci = idx(c), state.rng.chance(lp.exposeChancePerDay) else { continue }
            state.ex.powers[c] = nil
            state.enforcement = min(100, state.enforcement + lp.exposeEnforcement * difficulty.enforcementScale)
            state.countries[ci].alert = min(100, state.countries[ci].alert + lp.exposeAlert)
            news(LS("{0}警方扫荡了{1}，账本里有你的名字", name(c), p.name), .bad)
        }

        // 政府合作：走私太多会被翻脸
        let gd = exDef.govDeal
        for (c, d) in ex.deals {
            guard let ci = idx(c), state.countries[ci].smuggleShare > gd.maxSmuggleShare else { continue }
            var p = gd.betrayChance / 30
            if !idleOperatives(in: c, "charm").isEmpty { p *= 0.5 }
            guard state.rng.chance(p) else { continue }
            state.ex.deals[c] = nil
            state.countries[ci].alert = min(100, state.countries[ci].alert + gd.betrayAlert)
            bumpOversight(ci, .tax, 1)
            bumpOversight(ci, .customs, 0.6)
            news(LS("{0}发现你借合作的名义走私，当场翻脸，还把材料交给了海关", d.name), .bad)
        }
        // 合作国家生意扩张更快
        for (c, _) in ex.deals {
            guard let ci = idx(c) else { continue }
            let p = state.countries[ci].penetration
            if p > 0 { state.countries[ci].penetration = min(1, p + balance.baseSpread * gd.spreadBoost * p * (1 - p)) }
        }

        // 全球通缉
        if ex.wanted {
            let d = exDef.contraband
            state.enforcement = min(100, state.enforcement + d.wantedEnforcementPerDay * difficulty.enforcementScale)
            state.ex.stats.wantedDays = max(ex.stats.wantedDays, wantedDays)
            let running = state.routes.contains { $0.goodID == d.goodID }
            if !running && wantedDays >= d.liftAfterDays && state.enforcement < d.liftBelowEnforcement {
                state.ex.wanted = false
                state.ex.wantedSince = nil
                news(LS("红色通缉令悄悄撤销了。世界没有忘记，只是暂时累了"), .good)
            }
        }

        // 外星信号
        let al = exDef.alien
        if !ex.alienContact && day >= al.minDay && state.rng.chance(al.chancePerDay) {
            state.ex.alienContact = true
            news(LS("南太平洋尼莫点传来一段有规律的信号。破译出来只有一句话：「我们想做生意」"), .warn)
        }
        if let back = ex.alienShipDay, day >= back {
            state.ex.alienShipDay = nil
            state.ex.alienTrades += 1
            let left = al.boons.filter { !ex.boons.contains($0.id) }
            if let b = left.isEmpty ? nil : left[state.rng.int(left.count)] {
                state.ex.boons.append(b.id)
                news(LS("货船从{0}回来了，带回一件说不清来历的东西：{1}。{2}", al.stationName, b.name, b.text), .good)
            } else {
                let gain = al.shipCost * 3
                state.cash += gain
                news(LS("货船从{0}回来了，舱里是一批成色极高的稀有金属，卖了 {1}", al.stationName, Money.format(gain)), .good)
            }
        }

        // 统计
        state.ex.stats.maxHunt = max(ex.stats.maxHunt, state.agent.huntLevel)
        if let id = state.agent.identity { state.ex.stats.identitiesUsed.insert(id) }
        checkAchievements()
    }

    // MARK: 开局选项

    mutating func applyStartOptions(_ ids: [String]) {
        state.ex.startOptions = ids
        for id in ids {
            switch id {
            case "extraHouse":
                let hq = state.hq
                let used = Set(houses(in: hq).compactMap(\.city))
                let city = safehouseCities(hq).map(\.name).first { !used.contains($0) } ?? defaultSafehouseCity(hq)
                state.safehouses.append(makeHouse(hq, city: city))
            case "veteranOp":
                let names = opDef.codenames
                let sp = ["spy", "charm", "hacker"][state.rng.int(3)]
                let o = Operative(id: state.nextID, codename: names.isEmpty ? LS("老友") : names[state.rng.int(names.count)],
                                  specialty: sp, country: state.hq, skill: 0.85, loyalty: 85,
                                  salary: opDef.salaryBase + opDef.salarySkill * 0.85, hiredDay: state.dayInt)
                state.nextID += 1
                state.operatives = operatives + [o]
            case "seedMoney":
                state.cash += 15
            default: break
            }
        }
    }

    // MARK: 成就

    /// 这局算不算成就（作弊和旁观不算）
    var achievementsEligible: Bool { state.cheated != true && !state.isSpectator }

    private mutating func earn(_ id: String) {
        guard achievementsEligible, !ex.earned.contains(id), exDef.achievement(id) != nil else { return }
        state.ex.earned.append(id)
        state.ex.fresh.append(id)
        if let a = exDef.achievement(id) { news(LS("成就解锁：{0}", a.name), .good) }
    }

    mutating func checkAchievements(won: Bool = false) {
        guard achievementsEligible else { return }
        let s = ex.stats
        let branches = countriesAtTarget - 1
        if branches >= 1 { earn("firstBranch") }
        if branches >= 10 { earn("tenBranches") }
        if branches >= 40 { earn("worldEmpire") }
        if facilities.count >= 12 { earn("cityLord") }
        if s.takeovers >= 1 { earn("takeover") }
        if state.safehouses.count >= 10 { earn("houses10") }
        if s.bigEscapes >= 1 { earn("escapeArtist") }
        if state.agent.fakeDeaths >= 1 { earn("fakeDeath") }
        if Set(state.safehouses.map(\.country)).count >= 15 { earn("ghostNet") }
        if s.specialOps >= 6 { earn("spymaster") }
        if s.laundered >= 100 { earn("launder") }
        if s.shortProfit >= 80 { earn("bear") }
        if s.taxSaved >= 500 { earn("taxDodger") }
        if s.warDeliveries >= 10 { earn("warTrader") }
        if s.dealsSigned.count >= 3 { earn("partner") }
        if state.agent.heroActs >= 5 { earn("heroActs") }
        if state.agent.reputation >= 90 { earn("beloved") }
        if state.agent.allies.count >= 15 { earn("allies") }
        if s.wantedDays >= 100 { earn("allEnemies") }
        if s.identitiesUsed.count >= cfg.identities.count && !s.everBurned { earn("seventyTwo") }
        if ex.alienTrades >= 3 { earn("starMerchant") }
        // 1.17：日冕族
        if let c = state.space?.corona {
            if c.station != nil { earn("firstSignal") }
            if c.resonance >= 100 { earn("resonance") }
            if c.deep { earn("deepVoice") }
        }
        guard won else { return }
        if rivalsAlive.isEmpty && !rivals.isEmpty { earn("monopoly") }
        if !s.everSmuggled { earn("cleanWin") }
        if !ex.touchedContraband && state.agent.reputation >= 60 { earn("cleanHands") }
        if ex.touchedContraband { earn("bones") }
        if state.agent.fakeDeaths == 0 && s.maxHunt < 2 && state.difficultyID != "easy" { earn("neverExisted") }
        if (state.difficultyID == "hard" || state.difficultyID == "nightmare") && state.totalSeizures == 0 && s.everSmuggled { earn("untouchable") }
    }

    /// 界面弹完提示后清掉
    mutating func takeFreshAchievements() -> [String] {
        let f = ex.fresh
        if !f.isEmpty { state.ex.fresh = [] }
        return f
    }
}

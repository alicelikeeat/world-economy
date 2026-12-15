import Foundation

// MARK: - 主角「灯塔」
// 安全屋网络、追捕等级与包围圈、伪造死亡、多重身份、暗中行善的声望。
// 数值全部来自 game_config.json 里的 protagonist / safehouse / hunt / fakeDeath / identities / hero。
// 灯塔被军队追捕时只能躲和跑，没有任何战斗。

struct Safehouse: Codable, Hashable, Identifiable {
    var id: Int
    var country: String
    var builtDay: Int
    var stash: Double = 0             // 藏在这里的资金（百万美元）
}

struct AgentState: Codable, Hashable {
    var location: String              // 灯塔现在藏身的国家
    var identity: String?             // 当前掩护身份，nil = 身份已暴露
    var exposure: Double = 0          // 身份暴露度 0…100
    var burned: [String: Int] = [:]   // 已经暴露的身份 → 哪天之后才能再用
    var huntLevel: Int = 0
    var huntRadius: Double            // 包围圈半径（公里）
    var huntCenter: GeoPoint? = nil   // 追捕者掌握的最后位置
    var lastMoveDay: Double = -9999
    var lastFakeDeathDay: Double = -9999
    var reputation: Double = 0        // 民间声望 0…100
    var allies: [String] = []         // 暗中帮忙的国家
    var helped: [String: Int] = [:]   // 国家 → 上次暗中资助的日子
    var heroActs = 0
    var fakeDeaths = 0
    var escapes = 0
}

extension GameEngine {

    // MARK: 查询

    var agent: AgentState { state.agent }
    var protagonist: ProtagonistDef { cfg.protagonist }
    var huntLevelDef: HuntLevelDef { cfg.huntLevel(state.agent.huntLevel) }

    var identityDef: IdentityDef? { state.agent.identity.map { cfg.identity($0) } }

    /// 当前身份带来的效果
    func identityEffect(_ key: String) -> Double {
        guard let id = state.agent.identity else {
            return key == "seizure" ? 0.15 : 0       // 身份暴露期间，走私更容易被查
        }
        return cfg.identity(id).effects[key] ?? 0
    }

    func identityAvailable(_ id: String) -> Bool {
        guard let until = state.agent.burned[id] else { return true }
        return state.dayInt >= until
    }

    func safehouse(in country: String) -> Safehouse? { state.safehouses.first { $0.country == country } }
    var stashTotal: Double { state.safehouses.reduce(0) { $0 + $1.stash } }
    var atSafehouse: Bool { safehouse(in: state.agent.location) != nil }

    var agentPoint: GeoPoint { def(state.agent.location)?.labelPoint ?? GeoPoint(lat: 0, lon: 0) }

    /// 灯塔离包围圈边缘还有多少公里（没有包围圈时为 nil）
    var huntMarginKm: Double? {
        guard state.agent.huntLevel >= 2, let c = state.agent.huntCenter else { return nil }
        let d = Geo.distanceKm(c, agentPoint)
        return max(0, state.agent.huntRadius - d)
    }

    /// 包围圈每天收紧多少公里
    var huntShrinkPerDay: Double {
        let lv = huntLevelDef
        guard lv.shrinkKmPerDay > 0 else { return 0 }
        var s = lv.shrinkKmPerDay * difficulty.enforcementScale
        s *= max(0.5, 1 - cfg.hunt.allySlowdown * Double(state.agent.allies.count))
        if atSafehouse { s *= 0.75 }
        s *= policeHuntMult
        return s
    }

    /// 按现在的速度，还有几天包围圈收拢
    var daysUntilCaptured: Int? {
        guard let m = huntMarginKm, huntShrinkPerDay > 0 else { return nil }
        return Int((m / huntShrinkPerDay).rounded(.up))
    }

    var safehouseCost: Double {
        cfg.safehouse.baseCost * (1 + cfg.safehouse.costGrowth * Double(max(0, state.safehouses.count - 1)))
    }

    /// 能不能在某国开安全屋；不能就返回原因
    func canBuildSafehouse(_ country: String) -> String? {
        if safehouse(in: country) != nil { return "这里已经有安全屋了" }
        if state.safehouses.count >= cfg.safehouse.maxCount { return "安全屋数量已经到上限" }
        let p = cstate(country)?.penetration ?? 0
        if country != state.hq && p < cfg.safehouse.minPenetration {
            return "渗透率到 \(Int(cfg.safehouse.minPenetration * 100))% 才能在这里安顿"
        }
        if (cstate(country)?.alert ?? 0) >= 80 { return "这里正在全面封锁，太危险" }
        if state.cash < safehouseCost { return "资金不够" }
        return nil
    }

    var moveCooldownLeft: Int {
        max(0, Int((state.agent.lastMoveDay + cfg.safehouse.moveCooldownDays - state.day).rounded(.up)))
    }

    func canMove(to country: String) -> String? {
        if country == state.agent.location { return "灯塔已经在这里" }
        guard safehouse(in: country) != nil else { return "只能转移到自己的安全屋" }
        if isTravelBanned { return "\(name(state.agent.location))限制灯塔出境，暂时走不了" }
        if moveCooldownLeft > 0 { return "还要等 \(moveCooldownLeft) 天才能再次转移" }
        if state.cash < cfg.safehouse.moveCost { return "资金不够" }
        return nil
    }

    var isTravelBanned: Bool {
        state.effects.contains { $0.kind == "travelBan" && $0.target == state.agent.location }
    }

    var fakeDeathCooldownLeft: Int {
        max(0, Int((state.agent.lastFakeDeathDay + cfg.fakeDeath.cooldownDays - state.day).rounded(.up)))
    }

    var canFakeDeath: String? {
        if state.agent.huntLevel < cfg.fakeDeath.minLevel { return "只有被情报机构或军队追捕时才需要假死" }
        if fakeDeathCooldownLeft > 0 { return "上一次假死的风声还没过，还要等 \(fakeDeathCooldownLeft) 天" }
        return nil
    }

    func canSwitchIdentity(to id: String) -> String? {
        if state.agent.identity == id { return "正在用这个身份" }
        if !identityAvailable(id) { return "这个身份刚暴露过，暂时不能用" }
        if !atSafehouse { return "要在安全屋里才能换身份" }
        if state.cash < cfg.identity(id).switchCost { return "资金不够" }
        return nil
    }

    /// 暗中行善一次的花费
    var heroCost: Double { max(cfg.hero.minActCost, (max(0, netWorth) * cfg.hero.actCost).rounded()) }

    func canHelp(_ country: String) -> String? {
        if let last = state.agent.helped[country], state.dayInt - last < 60 {
            return "刚资助过，\(60 - (state.dayInt - last)) 天后才能再去"
        }
        if state.cash < heroCost { return "资金不够" }
        return nil
    }

    func isAlly(_ country: String) -> Bool { state.agent.allies.contains(country) }

    /// 安全屋、盟友和声望对查扣率的影响
    func agentSeizureFactor(_ i: Int) -> Double {
        let id = world.countries[i].id
        var f = 1.0
        if safehouse(in: id) != nil {
            f *= 1 - cfg.safehouse.seizureCut
        } else if world.countries[i].neighbors.contains(where: { safehouse(in: $0) != nil }) {
            f *= 1 - cfg.safehouse.neighborCut
        }
        if isAlly(id) { f *= 0.85 }
        f *= 1 - cfg.hero.seizureCutAt100 * state.agent.reputation / 100
        return max(0.2, f)
    }

    // MARK: 操作

    mutating func buildSafehouse(_ country: String) -> Bool {
        guard canBuildSafehouse(country) == nil else { return false }
        state.cash -= safehouseCost
        state.safehouses.append(Safehouse(id: state.nextID, country: country, builtDay: state.dayInt))
        state.nextID += 1
        news("灯塔在\(name(country))安顿了一处新的安全屋", .good)
        return true
    }

    mutating func moveAgent(to country: String) -> Bool {
        guard canMove(to: country) == nil else { return false }
        let from = state.agent.location
        state.cash -= cfg.safehouse.moveCost
        state.agent.location = country
        state.agent.lastMoveDay = state.day
        state.enforcement = min(100, state.enforcement + cfg.safehouse.moveEnforcement * difficulty.enforcementScale)
        if state.agent.huntLevel >= 2, let c = state.agent.huntCenter {
            let outside = Geo.distanceKm(c, agentPoint) > state.agent.huntRadius
            if outside {
                // 跳出了包围圈：追捕者丢失线索，只能在新地点重新撒网
                state.agent.huntCenter = agentPoint
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.moveBonusKm)
                state.agent.escapes += 1
                news("灯塔从\(name(from))连夜转移，追捕者扑了个空", .good)
            } else {
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.moveBonusKm * 0.35)
                news("灯塔转移到了\(name(country))，但还在包围圈里", .warn)
            }
        } else {
            news("灯塔悄悄转移到了\(name(country))的安全屋", .info)
        }
        return true
    }

    mutating func switchIdentity(to id: String) -> Bool {
        guard canSwitchIdentity(to: id) == nil else { return false }
        let idDef = cfg.identity(id)
        state.cash -= idDef.switchCost
        state.agent.identity = id
        state.agent.exposure = 0
        if state.agent.huntLevel >= 2 {
            state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.identityBonusKm)
        }
        news("灯塔换上了新的掩护身份：\(idDef.name)", .info)
        return true
    }

    mutating func stash(_ country: String, amount: Double) {
        guard let i = state.safehouses.firstIndex(where: { $0.country == country }) else { return }
        let a = amount > 0 ? min(amount, max(0, state.cash)) : max(amount, -state.safehouses[i].stash)
        state.safehouses[i].stash += a
        state.cash -= a
    }

    mutating func help(_ country: String) -> Bool {
        guard canHelp(country) == nil, let i = idx(country) else { return false }
        state.cash -= heroCost
        state.agent.helped[country] = state.dayInt
        state.agent.heroActs += 1
        state.countries[i].alert = max(0, state.countries[i].alert - cfg.hero.alertCut)
        gainReputation(cfg.hero.repPerAct)
        if state.agent.reputation >= cfg.hero.allyReputation { makeAlly(country) }
        news("有人匿名给\(name(country))的医院和学校送去了一大笔钱，人们说那是灯塔", .good)
        return true
    }

    mutating func gainReputation(_ v: Double) {
        let mult = v > 0 ? 1 + effect("repGain") : 1
        state.agent.reputation = min(100, max(0, state.agent.reputation + v * mult))
    }

    mutating func makeAlly(_ country: String) {
        guard !state.agent.allies.contains(country) else { return }
        state.agent.allies.append(country)
        news("\(name(country))有人开始暗中帮灯塔通风报信", .good)
    }

    mutating func addExposure(_ v: Double) {
        guard state.agent.identity != nil else { return }
        state.agent.exposure = min(100, max(0, state.agent.exposure + v))
        if state.agent.exposure >= 100 { burnIdentity() }
    }

    private mutating func burnIdentity() {
        guard let id = state.agent.identity else { return }
        let idDef = cfg.identity(id)
        state.agent.burned[id] = state.dayInt + Int(cfg.identityRules.burnDays)
        state.agent.identity = nil
        state.agent.exposure = 0
        if state.agent.huntLevel >= 2 {
            state.agent.huntRadius = max(0, state.agent.huntRadius - cfg.identityRules.burnRadiusCut)
        }
        news("灯塔的\(idDef.name)身份暴露了，赶快到安全屋换一个新身份", .bad)
    }

    /// 伪造死亡现场：甩掉追捕，但要牺牲这个地区的安全屋和一部分资金
    mutating func fakeDeath() -> Bool {
        guard canFakeDeath == nil else { return false }
        let fd = cfg.fakeDeath
        let region = def(state.agent.location)?.region
        let regionText = regionName(region)
        let sceneIdx = state.rng.int(fd.scenes.count)
        let scene = fd.scenes.isEmpty ? "灯塔在\(regionText)失踪了。" : fill(fd.scenes[sceneIdx], region: region)

        // 失去这个地区的安全屋（连同藏在里面的钱）
        let lost = state.safehouses.filter { def($0.country)?.region == region }
        let lostIDs = Set(lost.map(\.id))
        state.safehouses.removeAll { lostIDs.contains($0.id) }
        state.cash -= max(0, state.cash) * fd.cashLoss

        // 地区警觉下降，全球执法松懈
        for i in state.countries.indices where world.countries[i].region == region {
            state.countries[i].alert = max(0, state.countries[i].alert - fd.regionAlertCut)
        }
        state.enforcement *= fd.enforcementKeep

        // 换个地方、换个身份重新开始
        let dest = state.safehouses.max { (cstate($0.country)?.alert ?? 0) > (cstate($1.country)?.alert ?? 0) }?.country
        if let dest {
            state.agent.location = dest
        } else {
            let hq = state.hq
            state.agent.location = hq
            state.safehouses.append(Safehouse(id: state.nextID, country: hq, builtDay: state.dayInt))
            state.nextID += 1
        }
        let fresh = cfg.identities.map(\.id).filter { $0 != state.agent.identity && identityAvailable($0) }
        if let old = state.agent.identity { state.agent.burned[old] = state.dayInt + Int(cfg.identityRules.burnDays) }
        state.agent.identity = fresh.isEmpty ? cfg.identities.first?.id : fresh[state.rng.int(fresh.count)]
        state.agent.exposure = 0
        state.agent.lastFakeDeathDay = state.day
        state.agent.fakeDeaths += 1
        state.agent.huntCenter = nil
        state.agent.huntRadius = cfg.hunt.startRadiusKm
        state.agent.huntLevel = huntLevel(for: state.enforcement)

        news(scene, .warn)
        let lostText = lost.isEmpty ? "" : "，\(lost.count) 处安全屋随之废弃"
        news("各国宣布追捕结束\(lostText)。没人知道灯塔还活着", .good)
        return true
    }

    // MARK: 每日

    func huntLevel(for enforcement: Double) -> Int {
        cfg.hunt.levels.filter { enforcement >= $0.enforcement }.map(\.level).max() ?? 0
    }

    mutating func agentDaily() {
        let sh = cfg.safehouse

        // 安全屋维护费和它带来的关注
        state.cash -= sh.upkeepPerDay * Double(state.safehouses.count)
        for h in state.safehouses {
            if let i = idx(h.country) {
                state.countries[i].alert = min(100, state.countries[i].alert + sh.alertPerDay * difficulty.enforcementScale)
            }
        }

        // 严查国家可能突袭安全屋
        var raided: [Safehouse] = []
        for h in state.safehouses {
            guard let c = cstate(h.country), c.alert >= 70 else { continue }
            if state.rng.chance((c.alert - 60) / 100 * 0.01 * difficulty.enforcementScale) { raided.append(h) }
        }
        for h in raided where state.safehouses.count > 1 {
            state.safehouses.removeAll { $0.id == h.id }
            let lostStash = h.stash > 0 ? "，藏在里面的 \(Money.format(h.stash)) 也没了" : ""
            news("\(name(h.country))警方突袭了灯塔的一处安全屋\(lostStash)", .bad)
            if state.agent.location == h.country {
                // 灯塔及时撤到另一处安全屋
                if let next = state.safehouses.first?.country {
                    state.agent.location = next
                    news("灯塔在突袭前几分钟撤离，躲进了\(name(next))", .warn)
                }
                addExposure(25)
            }
        }

        // 资金为负时，自动动用藏起来的钱
        if state.cash < 0 && stashTotal > 0 {
            var need = -state.cash
            for i in state.safehouses.indices where need > 0 {
                let take = min(need, state.safehouses[i].stash)
                state.safehouses[i].stash -= take
                state.cash += take
                need -= take
            }
        }

        // 追捕等级
        let old = state.agent.huntLevel
        let lv = huntLevel(for: state.enforcement)
        if lv != old {
            state.agent.huntLevel = lv
            let d = cfg.huntLevel(lv)
            if lv > old {
                switch lv {
                case 1: news("\(d.agency)开始留意一个叫灯塔的人", .warn)
                case 2: news("\(d.agency)成立专案组追查灯塔，包围圈出现在地球上", .bad)
                case 3: news("\(d.agency)出动了，灯塔只能躲和跑", .bad)
                default: break
                }
            } else {
                news("追捕降级为「\(d.name)」", .good)
            }
            if lv >= 2 && old < 2 {
                state.agent.huntCenter = agentPoint
                state.agent.huntRadius = cfg.hunt.startRadiusKm
            }
            if lv < 2 {
                state.agent.huntCenter = nil
                state.agent.huntRadius = cfg.hunt.startRadiusKm
            }
        }

        // 身份暴露度
        if lv > 0 { addExposure(cfg.identityRules.exposurePerDayPerHunt * Double(lv)) }
        else if state.agent.identity != nil { state.agent.exposure = max(0, state.agent.exposure - 0.15) }

        // 声望慢慢淡去
        state.agent.reputation = max(0, state.agent.reputation - cfg.hero.repDecayPerDay)

        // 盟友通风报信
        if lv >= 2, !state.agent.allies.isEmpty,
           state.rng.chance(cfg.hero.tipChancePerDayPerAlly * Double(state.agent.allies.count)) {
            let ally = state.agent.allies[state.rng.int(state.agent.allies.count)]
            state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.allyTipKm)
            news("\(name(ally))的线人提前送来了搜捕名单，包围圈被撑开了", .good)
        }

        // 包围圈收紧
        if lv >= 2, let c = state.agent.huntCenter {
            // 追捕者慢慢逼近灯塔的真实位置
            let p = agentPoint
            let d = Geo.distanceKm(c, p)
            if d > 1 {
                let t = min(1, 120 / d)
                let v = Geo.vector(c) * Float(1 - t) + Geo.vector(p) * Float(t)
                state.agent.huntCenter = Geo.geo(v)
            }
            state.agent.huntRadius -= huntShrinkPerDay
            let margin = huntMarginKm ?? 1
            if (margin <= 0 || state.agent.huntRadius <= 60) && state.invincible == true {
                state.agent.huntCenter = nil
                state.agent.huntRadius = cfg.hunt.startRadiusKm
                news("包围圈收拢的那一刻，灯塔又一次凭空消失了", .info)
            } else if margin <= 0 || state.agent.huntRadius <= 60 {
                news("包围圈在\(name(state.agent.location))收拢，灯塔被捕了", .bad)
                finish(.lostCaptured)
                return
            }
            if let left = daysUntilCaptured, left == 15 {
                news("包围圈越来越小，大约 15 天后就会收拢。转移、换身份或者假死都能争取时间", .bad)
            }
        }
    }

    /// 灾难事件挑一个国家：人口多、收入低的地方更容易被选中
    mutating func disasterCountry() -> Int? {
        let cands: [(Int, Double)] = world.countries.indices.map { i in
            let e = state.econ[i]
            let poor = max(0.3, 2.2 - log10(max(500, e.gdpPerCapita)) / 2.2)
            return (i, sqrt(max(1, e.population / 1e6)) * poor)
        }
        return state.rng.weighted(cands)
    }
}

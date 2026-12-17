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
    // 1.5：每座城市可以有好几间
    var city: String? = nil           // 城市名
    var point: GeoPoint? = nil        // 在地图上的位置
    var label: String? = nil          // 「上海 2 号」这样的叫法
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
    // 1.5
    var houseID: Int? = nil           // 灯塔现在躲在哪一间安全屋
    var chases: Int? = nil            // 被街头追击过几次
    var lastChaseDay: Int? = nil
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

    func safehouse(in country: String) -> Safehouse? {
        if country == state.agent.location, let h = currentHouse { return h }
        return state.safehouses.first { $0.country == country }
    }
    func houses(in country: String) -> [Safehouse] { state.safehouses.filter { $0.country == country } }
    func houses(inCity city: String, country: String) -> [Safehouse] {
        state.safehouses.filter { $0.country == country && $0.city == city }
    }
    var stashTotal: Double { state.safehouses.reduce(0) { $0 + $1.stash } }
    /// 灯塔现在躲着的那一间
    var currentHouse: Safehouse? {
        let loc = state.agent.location
        if let id = state.agent.houseID, let h = state.safehouses.first(where: { $0.id == id && $0.country == loc }) { return h }
        return state.safehouses.first { $0.country == loc }
    }
    var atSafehouse: Bool { currentHouse != nil }

    func housePoint(_ h: Safehouse) -> GeoPoint { h.point ?? def(h.country)?.labelPoint ?? GeoPoint(lat: 0, lon: 0) }
    func houseName(_ h: Safehouse) -> String { h.label ?? (h.city.map { "\($0)" } ?? name(h.country)) }

    var agentPoint: GeoPoint {
        if let h = currentHouse { return housePoint(h) }
        return def(state.agent.location)?.labelPoint ?? GeoPoint(lat: 0, lon: 0)
    }

    /// 可以安顿安全屋的城市（按人口排），带上已经有几间
    func safehouseCities(_ country: String) -> [(name: String, point: GeoPoint, count: Int, capital: Bool)] {
        var out: [(name: String, point: GeoPoint, count: Int, capital: Bool)] = []
        for c in landingCities(country) {
            out.append((c.name, c.point, houses(inCity: c.name, country: country).count, c.capital))
        }
        if out.isEmpty, let d = def(country) {
            let n = d.name + LS("市区")
            out.append((n, d.labelPoint, houses(inCity: n, country: country).count, true))
        }
        return out
    }

    /// 没指定城市时，默认挑一座还有空位的大城市
    func defaultSafehouseCity(_ country: String) -> String? {
        let cap = cfg.business.chase.perCity
        let cities = safehouseCities(country)
        // 先挑还没有安全屋的城市，分散开更安全
        if let c = cities.first(where: { $0.count == 0 }) { return c.name }
        return cities.first { $0.count < cap }?.name
    }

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
        if state.expansion?.wanted == true { s *= exDef.contraband.wantedShrinkMult }
        s *= max(0.5, 1 - cfg.hunt.allySlowdown * Double(state.agent.allies.count))
        if let h = currentHouse {
            // 同一座城市安全屋越多，越好藏
            let m = Double(houses(inCity: h.city ?? "", country: h.country).count)
            s *= max(0.6, 0.75 - 0.05 * max(0, m - 1))
        }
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

    /// 1.10：在哪座城市买，价格跟着房价走
    func safehouseCost(city: String?, country: String) -> Double {
        (safehouseCost * rentMult(city ?? defaultSafehouseCity(country), country)).rounded()
    }

    /// 能不能在某国（某座城市）开安全屋；不能就返回原因
    func canBuildSafehouse(_ country: String, city: String? = nil) -> String? {
        let ch = cfg.business.chase
        if houses(in: country).count >= ch.perCountry { return LS("这个国家已经有 {0} 间安全屋了", ch.perCountry) }
        guard let c = city ?? defaultSafehouseCity(country) else { return LS("这里的城市都放满了") }
        if houses(inCity: c, country: country).count >= ch.perCity { return LS("{0}已经有 {1} 间安全屋了", c, ch.perCity) }
        if state.safehouses.count >= cfg.safehouse.maxCount { return LS("安全屋数量已经到上限") }
        let p = cstate(country)?.penetration ?? 0
        if country != state.hq && p < cfg.safehouse.minPenetration {
            return LS("渗透率到 {0}% 才能在这里安顿", Int(cfg.safehouse.minPenetration * 100))
        }
        if (cstate(country)?.alert ?? 0) >= 80 { return LS("这里正在全面封锁，太危险") }
        if state.cash < safehouseCost(city: c, country: country) { return LS("资金不够") }
        return nil
    }

    var moveCooldownLeft: Int {
        max(0, Int((state.agent.lastMoveDay + cfg.safehouse.moveCooldownDays - state.day).rounded(.up)))
    }

    func canMove(to country: String) -> String? {
        if country == state.agent.location { return LS("灯塔已经在这里") }
        guard let h = state.safehouses.first(where: { $0.country == country }) else { return LS("只能转移到自己的安全屋") }
        return canMove(toHouse: h.id)
    }

    /// 同一个国家里换一间安全屋：便宜、冷却短，也不惊动全球执法
    var localMoveCost: Double { cfg.safehouse.moveCost * cfg.business.chase.sameCountryMoveShare }
    var localCooldownLeft: Int {
        max(0, Int((state.agent.lastMoveDay + cfg.business.chase.sameCountryCooldown - state.day).rounded(.up)))
    }

    func canMove(toHouse id: Int) -> String? {
        guard let h = state.safehouses.first(where: { $0.id == id }) else { return LS("这间安全屋已经没了") }
        if h.id == currentHouse?.id { return LS("灯塔就在这里") }
        if h.country == state.agent.location {
            if localCooldownLeft > 0 { return LS("还要等 {0} 天才能再换地方", localCooldownLeft) }
            if state.cash < localMoveCost { return LS("资金不够") }
            return nil
        }
        if isTravelBanned { return LS("{0}限制灯塔出境，暂时走不了", name(state.agent.location)) }
        if moveCooldownLeft > 0 { return LS("还要等 {0} 天才能再次转移", moveCooldownLeft) }
        if state.cash < cfg.safehouse.moveCost { return LS("资金不够") }
        return nil
    }

    var isTravelBanned: Bool {
        state.effects.contains { $0.kind == "travelBan" && $0.target == state.agent.location }
    }

    var fakeDeathCooldownLeft: Int {
        max(0, Int((state.agent.lastFakeDeathDay + cfg.fakeDeath.cooldownDays - state.day).rounded(.up)))
    }

    var canFakeDeath: String? {
        if state.agent.huntLevel < cfg.fakeDeath.minLevel { return LS("只有被情报机构或军队追捕时才需要假死") }
        if fakeDeathCooldownLeft > 0 { return LS("上一次假死的风声还没过，还要等 {0} 天", fakeDeathCooldownLeft) }
        return nil
    }

    func canSwitchIdentity(to id: String) -> String? {
        if state.agent.identity == id { return LS("正在用这个身份") }
        if !identityAvailable(id) { return LS("这个身份刚暴露过，暂时不能用") }
        if !atSafehouse { return LS("要在安全屋里才能换身份") }
        if state.cash < cfg.identity(id).switchCost { return LS("资金不够") }
        return nil
    }

    /// 暗中行善一次的花费
    var heroCost: Double { max(cfg.hero.minActCost, (max(0, netWorth) * cfg.hero.actCost).rounded()) }

    func canHelp(_ country: String) -> String? {
        if let last = state.agent.helped[country], state.dayInt - last < 60 {
            return LS("刚资助过，{0} 天后才能再去", 60 - (state.dayInt - last))
        }
        if state.cash < heroCost { return LS("资金不够") }
        return nil
    }

    func isAlly(_ country: String) -> Bool { state.agent.allies.contains(country) }

    /// 安全屋、盟友和声望对查扣率的影响
    func agentSeizureFactor(_ i: Int) -> Double {
        let id = world.countries[i].id
        var f = 1.0
        let n = Double(houses(in: id).count)
        if n > 0 {
            f *= 1 - min(0.35, cfg.safehouse.seizureCut * (1 + 0.3 * (n - 1)))
        } else if world.countries[i].neighbors.contains(where: { safehouse(in: $0) != nil }) {
            f *= 1 - cfg.safehouse.neighborCut
        }
        if isAlly(id) { f *= 0.85 }
        f *= operativeSeizureFactor(id)
        f *= baseSeizureFactor(id)
        f *= 1 - cfg.hero.seizureCutAt100 * state.agent.reputation / 100
        return max(0.2, f)
    }

    // MARK: 操作

    @discardableResult
    mutating func buildSafehouse(_ country: String, city: String? = nil) -> Bool {
        guard canBuildSafehouse(country, city: city) == nil,
              let c = city ?? defaultSafehouseCity(country) else { return false }
        state.cash -= safehouseCost(city: c, country: country)
        state.safehouses.append(makeHouse(country, city: c))
        news(LS("灯塔在{0}{1}安顿了一处新的安全屋", name(country), c), .good)
        return true
    }

    /// 在城市里挑一个不重样的位置（同城几间分散在不同街区）
    mutating func makeHouse(_ country: String, city: String?) -> Safehouse {
        let cities = safehouseCities(country)
        // 1.10：任何一座城市都能落脚，不只是名单上的几座
        var cName: String? = nil
        var cPoint: GeoPoint? = nil
        if let hit = cities.first(where: { $0.name == city }) {
            cName = hit.name; cPoint = hit.point
        } else if let n = city, let pd = (PlacesData.shared.byCountry[country] ?? []).first(where: { $0.kind == .city && $0.name == n }) {
            cName = pd.name; cPoint = pd.point
        } else if let first = cities.first {
            cName = first.name; cPoint = first.point
        }
        let base: GeoPoint = cPoint ?? def(country)?.labelPoint ?? GeoPoint(lat: 0, lon: 0)
        let k = houses(inCity: cName ?? "", country: country).count
        var p = base
        if k > 0 {
            let ang = Double(k) * 2.4 + state.rng.double()
            let km = 3 + state.rng.double() * 5
            let dLat: Double = km / 111 * sin(ang)
            let dLon: Double = km / (111 * max(0.2, cos(base.lat * .pi / 180))) * cos(ang)
            p = GeoPoint(lat: base.lat + dLat, lon: base.lon + dLon)
        }
        let label: String = cName.map { LS("{0} {1} 号", $0, k + 1) } ?? name(country)
        let h = Safehouse(id: state.nextID, country: country, builtDay: state.dayInt, city: cName, point: p, label: label)
        state.nextID += 1
        return h
    }

    mutating func moveAgent(to country: String) -> Bool {
        guard let h = state.safehouses.first(where: { $0.country == country }) else { return false }
        return moveAgent(toHouse: h.id)
    }

    @discardableResult
    mutating func moveAgent(toHouse id: Int) -> Bool {
        guard canMove(toHouse: id) == nil, let h = state.safehouses.first(where: { $0.id == id }) else { return false }
        let country = h.country
        if country == state.agent.location {
            state.cash -= localMoveCost
            state.agent.houseID = h.id
            state.agent.lastMoveDay = state.day - cfg.safehouse.moveCooldownDays + cfg.business.chase.sameCountryCooldown
            if state.agent.huntLevel >= 2 {
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + 150)
            }
            news(LS("灯塔换到了{0}", houseName(h)), .info)
            return true
        }
        let from = state.agent.location
        state.cash -= cfg.safehouse.moveCost
        state.agent.location = country
        state.agent.houseID = h.id
        state.agent.lastMoveDay = state.day
        state.enforcement = min(100, state.enforcement + cfg.safehouse.moveEnforcement * difficulty.enforcementScale)
        if state.agent.huntLevel >= 2, let c = state.agent.huntCenter {
            let outside = Geo.distanceKm(c, agentPoint) > state.agent.huntRadius
            if outside {
                // 跳出了包围圈：追捕者丢失线索，只能在新地点重新撒网
                state.agent.huntCenter = agentPoint
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.moveBonusKm)
                state.agent.escapes += 1
                news(LS("灯塔从{0}连夜转移，追捕者扑了个空", name(from)), .good)
            } else {
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.moveBonusKm * 0.35)
                news(LS("灯塔转移到了{0}，但还在包围圈里", name(country)), .warn)
            }
        } else {
            news(LS("灯塔悄悄转移到了{0}的安全屋", name(country)), .info)
        }
        return true
    }

    mutating func switchIdentity(to id: String) -> Bool {
        guard canSwitchIdentity(to: id) == nil else { return false }
        let idDef = cfg.identity(id)
        state.cash -= idDef.switchCost
        state.agent.identity = id
        state.agent.exposure = 0
        state.ex.stats.identitiesUsed.insert(id)
        if state.agent.huntLevel >= 2 {
            state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + cfg.hunt.identityBonusKm)
        }
        news(LS("灯塔换上了新的掩护身份：{0}", idDef.name), .info)
        return true
    }

    mutating func stash(_ country: String, amount: Double) {
        guard let h = safehouse(in: country) else { return }
        stash(house: h.id, amount: amount)
    }

    mutating func stash(house id: Int, amount: Double) {
        guard let i = state.safehouses.firstIndex(where: { $0.id == id }) else { return }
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
        news(LS("有人匿名给{0}的医院和学校送去了一大笔钱，人们说那是灯塔", name(country)), .good)
        return true
    }

    mutating func gainReputation(_ v: Double) {
        let mult = v > 0 ? 1 + effect("repGain") : 1
        state.agent.reputation = min(100, max(0, state.agent.reputation + v * mult))
    }

    mutating func makeAlly(_ country: String) {
        guard !state.agent.allies.contains(country) else { return }
        state.agent.allies.append(country)
        news(LS("{0}有人开始暗中帮灯塔通风报信", name(country)), .good)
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
        state.ex.stats.everBurned = true
        if state.agent.huntLevel >= 2 {
            state.agent.huntRadius = max(0, state.agent.huntRadius - cfg.identityRules.burnRadiusCut)
        }
        news(LS("灯塔的{0}身份暴露了，赶快到安全屋换一个新身份", idDef.name), .bad)
    }

    /// 伪造死亡现场：甩掉追捕，但要牺牲这个地区的安全屋和一部分资金
    mutating func fakeDeath() -> Bool {
        guard canFakeDeath == nil else { return false }
        let fd = cfg.fakeDeath
        let region = def(state.agent.location)?.region
        let regionText = regionName(region)
        let sceneIdx = state.rng.int(fd.scenes.count)
        let scene = fd.scenes.isEmpty ? LS("灯塔在{0}失踪了。", regionText) : fill(fd.scenes[sceneIdx], region: region)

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
            state.agent.houseID = state.safehouses.first { $0.country == dest }?.id
        } else {
            let hq = state.hq
            state.agent.location = hq
            let h = makeHouse(hq, city: defaultSafehouseCity(hq))
            state.safehouses.append(h)
            state.agent.houseID = h.id
        }
        let fresh = cfg.identities.map(\.id).filter { $0 != state.agent.identity && identityAvailable($0) }
        if let old = state.agent.identity { state.agent.burned[old] = state.dayInt + Int(cfg.identityRules.burnDays) }
        state.agent.identity = fresh.isEmpty ? cfg.identities.first?.id : fresh[state.rng.int(fresh.count)]
        state.agent.exposure = 0
        state.agent.lastFakeDeathDay = state.day
        state.agent.fakeDeaths += 1
        // 没在运违禁品的话，「灯塔已死」也让红色通缉令失效
        if state.expansion?.wanted == true && !state.routes.contains(where: { $0.goodID == exDef.contraband.goodID }) {
            state.ex.wanted = false
            state.ex.wantedSince = nil
        }
        if let id = state.agent.identity { state.ex.stats.identitiesUsed.insert(id) }
        state.agent.huntCenter = nil
        state.agent.huntRadius = cfg.hunt.startRadiusKm
        state.agent.huntLevel = huntLevel(for: state.enforcement)

        news(scene, .warn)
        let lostText = lost.isEmpty ? "" : LS("，{0} 处安全屋随之废弃", lost.count)
        news(LS("各国宣布追捕结束{0}。没人知道灯塔还活着", lostText), .good)
        return true
    }

    // MARK: 每日

    func huntLevel(for enforcement: Double) -> Int {
        let lv = cfg.hunt.levels.filter { enforcement >= $0.enforcement }.map(\.level).max() ?? 0
        // 全球通缉：至少是情报机构追查
        return state.expansion?.wanted == true ? max(lv, exDef.contraband.wantedHuntFloor) : lv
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
            let spy = idleOperatives(in: h.country, "spy").isEmpty ? 1.0 : 0.5
            if state.rng.chance((c.alert - 60) / 100 * 0.01 * difficulty.enforcementScale * spy) { raided.append(h) }
        }
        for h in raided where state.safehouses.count > 1 {
            raidHouse(h, by: LS("警方"))
            if state.chase != nil { return }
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
                case 1: news(LS("{0}开始留意一个叫灯塔的人", d.agency), .warn)
                case 2: news(LS("{0}成立专案组追查灯塔，包围圈出现在地球上", d.agency), .bad)
                case 3: news(LS("{0}出动了，灯塔只能躲和跑", d.agency), .bad)
                default: break
                }
            } else {
                news(LS("追捕降级为「{0}」", d.name), .good)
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
            news(LS("{0}的线人提前送来了搜捕名单，包围圈被撑开了", name(ally)), .good)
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
                news(LS("包围圈收拢的那一刻，灯塔又一次凭空消失了"), .info)
            } else if margin <= 0 || state.agent.huntRadius <= 60 {
                // 包围圈收拢：最后一搏，街头追击
                news(LS("包围圈在{0}收拢，警笛从四面八方响起", name(state.agent.location)), .bad)
                startChase(reason: .ring)
                return
            }
            if let left = daysUntilCaptured, left == 15 {
                news(LS("包围圈越来越小，大约 15 天后就会收拢。转移、换身份或者假死都能争取时间"), .bad)
            }
        }
    }

    /// 一间安全屋被突袭。灯塔正好在里面的话，进入街头追击
    mutating func raidHouse(_ h: Safehouse, by who: String) {
        let wasHere = currentHouse?.id == h.id
        state.safehouses.removeAll { $0.id == h.id }
        let lostStash = h.stash > 0 ? LS("，藏在里面的 {0} 也没了", Money.format(h.stash)) : ""
        news(LS("{0}{1}突袭了灯塔在{2}的安全屋{3}", name(h.country), who, houseName(h), lostStash), .bad)
        if wasHere {
            state.agent.houseID = nil
            if state.invincible == true || state.chase != nil {
                if let next = state.safehouses.first {
                    state.agent.location = next.country
                    state.agent.houseID = next.id
                }
                addExposure(20)
            } else {
                startChase(reason: .raid, from: housePoint(h))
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

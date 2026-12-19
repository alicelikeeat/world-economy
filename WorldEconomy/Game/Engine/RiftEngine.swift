import Foundation

// MARK: - 1.15 多重宇宙篇
// 赢过一局太空篇，主界面就会出现「多重宇宙篇」。新开一局：你的总部里多了一座裂隙站，
// 能穿到禁酒年代、冷战年代和 2080 年。每个世界先付一次勘察费、建锚点安全屋，
// 再从锚点派货：在同一个世界里倒卖年代货，或者把 2080 年的超前货带回过去。
// 超前货卖得最贵，但悖论值涨得快；悖论值到顶，时间线会自我修复，抹掉你在过去的一处产业。
// 时序署追的是穿越的人：热度太高会突袭锚点。
// 在过去的世界里锚点够级别，就能留下「回响」：在主世界（地球这一局）变成一点好处。一局最多三处，影响小。

struct RiftAnchor: Codable, Hashable, Identifiable {
    var world: String
    var port: String
    var level: Int
    var built: Int
    /// 被突袭后关闭到哪天
    var closedUntil: Int? = nil
    var id: String { "\(world).\(port)" }
}

struct RiftRun: Codable, Hashable, Identifiable {
    var id: Int
    /// 从哪个世界、哪个锚点出发
    var world: String
    var from: String
    /// 送到哪个世界、哪个港口（超前货送去过去的世界）
    var toWorld: String
    var to: String
    var good: String
    var crates: Int
    /// 进货花了多少（卖价按它算）
    var cost: Double
    var departDay: Double
    var arriveDay: Double
    var smuggle: Bool
    var future: Bool
}

/// 一趟货能去的地方
struct RiftDest: Hashable, Identifiable {
    let world: String
    let port: String
    var id: String { "\(world).\(port)" }
}

struct RiftState: Codable, Hashable {
    var anchors: [RiftAnchor] = []
    var runs: [RiftRun] = []
    /// 被查住、等你决定的一趟货
    var held: RiftRun? = nil
    /// 付过勘察费的世界
    var visited: [String] = []
    /// 悖论值 0…100、时序署的热度 0…100
    var paradox = 0.0
    var chrono = 0.0
    /// 裂隙营收（交完税以后从时代世界拿回来的钱），以及每个世界各赚了多少
    var revenue = 0.0
    var worldRevenue: [String: Double] = [:]
    var delivered = 0
    var seized = 0
    var repairs = 0
    /// 留下的回响（回响的 id）
    var echoes: [String] = []
    /// 上一局带过来的声望
    var prestige = 0.0
    var log: [String] = []
}

/// 多重宇宙篇的解锁和上一局的声望（存在手机上，跟存档无关）
enum RiftUnlock {
    static let key = "dc.rift.unlocked"
    static let prestigeKey = "dc.rift.prestige"

    static var unlocked: Bool { UserDefaults.standard.bool(forKey: key) }
    static var prestige: Double { UserDefaults.standard.double(forKey: prestigeKey) }

    /// 一局结束时调用：赢下的是太空篇，就解锁多重宇宙篇，并记下声望
    static func record(won: Bool, space: Bool, score: Int) {
        guard won && space else { return }
        UserDefaults.standard.set(true, forKey: key)
        let p = min(GameConfig.shared.rift?.prestigeMax ?? 200, Double(score) / 40)
        UserDefaults.standard.set(max(prestige, p.rounded()), forKey: prestigeKey)
    }
}

extension GameEngine {

    var riftDef: RiftDef? { cfg.rift }
    var rift: RiftState? { state.rift }
    var isRiftGame: Bool { state.rift != nil }

    mutating func withRift(_ f: (inout RiftState) -> Void) {
        guard var s = state.rift else { return }
        f(&s)
        state.rift = s
    }

    private mutating func riftLog(_ text: String) {
        let line = LS("第 {0} 天：{1}", state.dayInt, text)
        withRift {
            $0.log.insert(line, at: 0)
            if $0.log.count > 30 { $0.log.removeLast($0.log.count - 30) }
        }
    }

    // MARK: 开局

    mutating func setupRift(prestige: Double) {
        guard let d = riftDef else { return }
        var s = RiftState()
        s.prestige = min(d.prestigeMax, max(0, prestige))
        state.rift = s
        state.cash += d.startCash + s.prestige
        state.influence += d.startInfluence
        news(LS("你的总部地下多了一座裂隙站。禁酒年代、冷战年代和 2080 年的门都开了。"), .good)
        if s.prestige > 0 { news(LS("上一局的声望折成 {0} 启动资金", Money.format(s.prestige)), .info) }
    }

    // MARK: 查询

    func riftWorld(_ id: String) -> RiftWorldDef? { riftDef?.world(id) }
    func anchors(in world: String) -> [RiftAnchor] { (rift?.anchors ?? []).filter { $0.world == world } }
    func anchor(_ world: String, _ port: String) -> RiftAnchor? { rift?.anchors.first { $0.world == world && $0.port == port } }
    func anchorOpen(_ a: RiftAnchor) -> Bool { a.closedUntil.map { state.dayInt >= $0 } ?? true }
    func visited(_ world: String) -> Bool { rift?.visited.contains(world) == true }
    /// 这个世界里最高的锚点等级（没有就是 0）
    func topLevel(_ world: String) -> Int { anchors(in: world).map(\.level).max() ?? 0 }

    /// 这个世界同时能跑几趟：最高那级锚点的趟数，每多一个锚点多一趟
    func runSlots(_ world: String) -> Int {
        guard let d = riftDef else { return 0 }
        let a = anchors(in: world)
        guard let top = a.map(\.level).max() else { return 0 }
        return d.level(top).runs + max(0, a.count - 1)
    }
    func runsActive(_ world: String) -> Int {
        (rift?.runs ?? []).filter { $0.world == world }.count + (rift?.held?.world == world ? 1 : 0)
    }
    func crateCapacity(_ world: String, _ port: String) -> Int {
        guard let d = riftDef, let a = anchor(world, port) else { return 0 }
        return d.level(a.level).crates
    }

    /// 一箱的进价
    func riftBuyPrice(_ w: RiftWorldDef, _ g: RiftGoodDef, at port: String) -> Double {
        g.price * (g.from.contains(port) ? 1 : (riftDef?.offSourceMult ?? 1.4))
    }

    /// 这批货送到那里算不算违禁品
    func riftIsContraband(_ g: RiftGoodDef, toWorld: String, to port: String, from world: String) -> Bool {
        if g.future == true && toWorld != world { return true }
        if g.contraband == true { return true }
        if let e = g.embargo, riftWorld(toWorld)?.port(port)?.bloc == e { return true }
        return false
    }

    func riftSaleMult(_ g: RiftGoodDef, from world: String, toWorld: String, to port: String) -> Double {
        if toWorld != world { return g.futureMult ?? 4 }
        return g.sell[port] ?? 1.0
    }

    func riftDays(_ w: RiftWorldDef, from: String, toWorld: String, to: String) -> Int {
        if toWorld != w.id { return riftDef?.futureDays ?? 10 }
        guard let a = w.port(from), let b = w.port(to) else { return 5 }
        let km = Geo.distanceKm(GeoPoint(lat: a.lat, lon: a.lon), GeoPoint(lat: b.lat, lon: b.lon))
        return max(3, Int((km / max(50, w.kmPerDay)).rounded(.up)))
    }

    /// 被查住的概率：同一个世界看港口海关，超前货看时序署
    func riftInterceptChance(_ w: RiftWorldDef, toWorld: String, to port: String) -> Double {
        guard let d = riftDef else { return 0 }
        let chrono = rift?.chrono ?? 0
        let p: Double
        if toWorld != w.id {
            p = d.interceptBase * 0.6 * (0.5 + chrono / 100)
        } else {
            let customs = w.port(port)?.customs ?? 0.5
            p = d.interceptBase * customs * (0.6 + chrono / 100)
        }
        return min(0.9, max(0.03, p * difficulty.seizureScale))
    }

    struct RiftQuote: Hashable {
        var buy: Double
        var sale: Double
        var tax: Double
        var days: Int
        var smuggle: Bool
        var paradox: Double
        var net: Double { sale - tax - buy }
    }

    func riftQuote(world: String, from: String, toWorld: String, to: String, good: String, crates: Int) -> RiftQuote? {
        guard let d = riftDef, let w = riftWorld(world), let tw = riftWorld(toWorld), let g = w.good(good) else { return nil }
        let buy = riftBuyPrice(w, g, at: from) * Double(crates)
        let smug = riftIsContraband(g, toWorld: toWorld, to: to, from: world)
        let sale = buy / (g.from.contains(from) ? 1 : d.offSourceMult) * riftSaleMult(g, from: world, toWorld: toWorld, to: to)
        let tax = smug ? 0 : sale * (tw.port(to)?.tax ?? 0.1)
        let paradox = toWorld != world ? Double(crates) * d.paradoxPerCrate : 0
        return RiftQuote(buy: buy, sale: sale, tax: tax, days: riftDays(w, from: from, toWorld: toWorld, to: to), smuggle: smug, paradox: paradox)
    }

    /// 能送去哪些港口：同一个世界里别的港口；超前货还能送去过去世界里有锚点的港口
    func riftDestinations(world: String, from: String, good: String) -> [RiftDest] {
        guard let d = riftDef, let w = riftWorld(world), let g = w.good(good) else { return [] }
        var out = w.livePorts.filter { $0.id != from }.map { RiftDest(world: world, port: $0.id) }
        if g.future == true {
            for pw in d.worlds where pw.past {
                for a in anchors(in: pw.id) { out.append(RiftDest(world: pw.id, port: a.port)) }
            }
        }
        return out
    }

    func canSendRun(world: String, from: String, toWorld: String, to: String, good: String, crates: Int) -> String? {
        guard let w = riftWorld(world), let tw = riftWorld(toWorld), let g = w.good(good) else { return LS("这局不是多重宇宙篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        guard let a = anchor(world, from) else { return LS("先在这里建锚点") }
        if !anchorOpen(a) { return LS("这个锚点被时序署查封，第 {0} 天才能重开", a.closedUntil ?? 0) }
        if toWorld == world && to == from { return LS("出发和目的地是同一个港口") }
        if tw.port(to)?.drowned == true { return LS("那个港口已经沉到海里了") }
        if toWorld != world {
            if g.future != true { return LS("只有超前货能带去别的世界") }
            if !tw.past { return LS("超前货只能带回过去") }
            if anchor(toWorld, to) == nil { return LS("超前货只能送到你在过去的锚点") }
        }
        if runsActive(world) >= runSlots(world) { return LS("{0}同时只能跑 {1} 趟，先升级锚点", LD(w.name), runSlots(world)) }
        let cap = crateCapacity(world, from)
        if crates < 1 || crates > cap { return LS("一趟最多装 {0} 箱", cap) }
        guard let q = riftQuote(world: world, from: from, toWorld: toWorld, to: to, good: good, crates: crates) else { return LS("算不出价钱") }
        if state.cash < q.buy { return LS("钱不够，这一趟要 {0}", Money.format(q.buy)) }
        return nil
    }

    // MARK: 操作

    @discardableResult
    mutating func sendRun(world: String, from: String, toWorld: String, to: String, good: String, crates: Int) -> Bool {
        guard canSendRun(world: world, from: from, toWorld: toWorld, to: to, good: good, crates: crates) == nil,
              let w = riftWorld(world), let tw = riftWorld(toWorld), let g = w.good(good),
              let q = riftQuote(world: world, from: from, toWorld: toWorld, to: to, good: good, crates: crates) else { return false }
        state.cash -= q.buy
        let r = RiftRun(id: state.nextID, world: world, from: from, toWorld: toWorld, to: to, good: good, crates: crates, cost: q.buy,
                        departDay: state.day, arriveDay: state.day + Double(q.days), smuggle: q.smuggle, future: toWorld != world)
        state.nextID += 1
        withRift { $0.runs.append(r) }
        let dest = tw.port(to)?.name ?? to
        if toWorld != world {
            news(LS("{0} 箱{1}穿过裂隙，送往{2}的{3}，{4} 天后到", crates, LD(g.name), LD(tw.name), dest, q.days), .info)
        } else {
            news(LS("{0}：{1} 箱{2}从 {3} 发往 {4}，{5} 天后到", LD(w.name), crates, LD(g.name), w.port(from)?.name ?? from, dest, q.days), .info)
        }
        riftLog(LS("{0}发往 {1}：{2} 箱{3}{4}", LD(w.name), dest, crates, LD(g.name), q.smuggle ? LS("（走私）") : ""))
        return true
    }

    func anchorBuildCost(_ world: String) -> Double {
        guard let d = riftDef, let w = riftWorld(world) else { return 0 }
        return d.level(1).cost + (visited(world) ? 0 : w.crossingCost)
    }
    func anchorUpgradeCost(_ a: RiftAnchor) -> Double { riftDef?.level(a.level + 1).cost ?? 0 }

    func canBuildAnchor(_ world: String, _ port: String) -> String? {
        guard let w = riftWorld(world), let p = w.port(port) else { return LS("这局不是多重宇宙篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if p.drowned == true { return LS("那个港口已经沉到海里了") }
        if anchor(world, port) != nil { return LS("这里已经有锚点了") }
        let cost = anchorBuildCost(world)
        if state.cash < cost { return LS("钱不够，要 {0}", Money.format(cost)) }
        return nil
    }

    @discardableResult
    mutating func buildAnchor(_ world: String, _ port: String) -> Bool {
        guard canBuildAnchor(world, port) == nil, let w = riftWorld(world) else { return false }
        let first = !visited(world)
        state.cash -= anchorBuildCost(world)
        let a = RiftAnchor(world: world, port: port, level: 1, built: state.dayInt)
        withRift { s in
            s.anchors.append(a)
            if !s.visited.contains(world) { s.visited.append(world) }
        }
        let pname = w.port(port)?.name ?? port
        if first { news(LS("你第一次穿到了{0}（{1} 年），在 {2} 建了锚点", LD(w.name), w.year, pname), .good) }
        else { news(LS("你在{0}的 {1} 又建了一个锚点", LD(w.name), pname), .good) }
        riftLog(LS("在{0}的 {1} 建锚点", LD(w.name), pname))
        return true
    }

    func canUpgradeAnchor(_ world: String, _ port: String) -> String? {
        guard let d = riftDef else { return LS("这局不是多重宇宙篇") }
        guard let a = anchor(world, port) else { return LS("这里还没有锚点") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if a.level >= d.maxLevel { return LS("已经满级") }
        if state.cash < anchorUpgradeCost(a) { return LS("钱不够，要 {0}", Money.format(anchorUpgradeCost(a))) }
        return nil
    }

    @discardableResult
    mutating func upgradeAnchor(_ world: String, _ port: String) -> Bool {
        guard canUpgradeAnchor(world, port) == nil, let d = riftDef, let w = riftWorld(world), let a = anchor(world, port) else { return false }
        state.cash -= anchorUpgradeCost(a)
        withRift { s in
            if let i = s.anchors.firstIndex(where: { $0.id == a.id }) { s.anchors[i].level += 1 }
        }
        let lv = d.level(a.level + 1)
        news(LS("{0}的 {1} 锚点升到 {2} 级：一趟 {3} 箱", LD(w.name), w.port(port)?.name ?? port, a.level + 1, lv.crates), .good)
        return true
    }

    // MARK: 回响

    func echoesIn(_ world: String) -> Int {
        guard let w = riftWorld(world) else { return 0 }
        let ids = Set((w.echoes ?? []).map(\.id))
        return (rift?.echoes ?? []).filter { ids.contains($0) }.count
    }

    func canPlaceEcho(_ world: String, _ echo: String) -> String? {
        guard let d = riftDef, let w = riftWorld(world), let e = w.echoes?.first(where: { $0.id == echo }) else { return LS("这局不是多重宇宙篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if !w.past { return LS("只有过去的世界能留下回响") }
        if rift?.echoes.contains(echo) == true { return LS("这处回响已经留下了") }
        if (rift?.echoes.count ?? 0) >= d.maxEchoes { return LS("一局最多留 {0} 处回响", d.maxEchoes) }
        if echoesIn(world) >= d.echoesPerWorld { return LS("每个世界最多留 {0} 处回响", d.echoesPerWorld) }
        if topLevel(world) < d.echoLevel { return LS("先把{0}的一个锚点升到 {1} 级", LD(w.name), d.echoLevel) }
        if state.cash < e.cost { return LS("钱不够，要 {0}", Money.format(e.cost)) }
        return nil
    }

    @discardableResult
    mutating func placeEcho(_ world: String, _ echo: String) -> Bool {
        guard canPlaceEcho(world, echo) == nil, let d = riftDef, let w = riftWorld(world),
              let e = w.echoes?.first(where: { $0.id == echo }) else { return false }
        state.cash -= e.cost
        withRift { s in
            s.echoes.append(echo)
            s.paradox = min(100, s.paradox + d.echoParadox)
        }
        for ef in e.effects { applyEcho(ef) }
        news(LS("回响：{0}。{1}", LD(e.name), LD(e.text)), .good)
        riftLog(LS("在{0}留下回响「{1}」", LD(w.name), LD(e.name)))
        return true
    }

    private mutating func applyEcho(_ ef: EffectDef) {
        switch ef.type {
        case "cash": state.cash += ef.amount
        case "influence": state.influence += ef.amount
        case "passive": state.passiveAdjust += ef.amount
        case "enforcement": state.enforcement = min(100, max(0, state.enforcement + ef.amount))
        case "reputation": gainReputation(ef.amount)
        default: break
        }
    }

    // MARK: 胜负

    var riftWinLevel: Int { riftDef?.winLevel[state.difficultyID] ?? 2 }
    var riftRevenueTarget: Double { difficulty.targetNetWorth * (riftDef?.winRevenueShareBy?[state.difficultyID] ?? riftDef?.winRevenueShare ?? 3) }
    /// 锚点够级别的世界
    var riftGoalWorlds: Int { (riftDef?.worlds ?? []).filter { topLevel($0.id) >= riftWinLevel }.count }
    var riftWorldCount: Int { riftDef?.worlds.count ?? 3 }
    var riftWon: Bool {
        guard let s = rift else { return false }
        return riftGoalWorlds >= riftWorldCount && s.revenue >= riftRevenueTarget && s.paradox < (riftDef?.paradoxRepair ?? 100)
    }

    /// 锚点也算身家
    var riftAssets: Double {
        guard let d = riftDef, let s = rift else { return 0 }
        return s.anchors.reduce(0) { sum, a in
            sum + (1...max(1, a.level)).reduce(0.0) { $0 + d.level($1).cost } * 0.5
        }
    }

    // MARK: 每天

    mutating func riftDaily() {
        guard let d = riftDef, state.rift != nil else { return }
        let day = state.dayInt

        // 悖论值、时序署热度慢慢降；锚点的小收入
        var income = 0.0
        withRift { s in
            s.paradox = max(0, s.paradox - d.paradoxDecay)
            s.chrono = max(0, s.chrono - d.chronoDecay)
            for i in s.anchors.indices {
                if let u = s.anchors[i].closedUntil {
                    if day < u { continue }
                    s.anchors[i].closedUntil = nil
                }
                let inc = d.level(s.anchors[i].level).income
                income += inc
                s.worldRevenue[s.anchors[i].world, default: 0] += inc
            }
            s.revenue += income
        }
        state.cash += income
        state.totalRevenue += income

        // 到港的货
        let now = state.day
        let arrived = (rift?.runs ?? []).filter { $0.arriveDay <= now }
        if !arrived.isEmpty { withRift { s in s.runs.removeAll { $0.arriveDay <= now } } }
        for r in arrived { riftArrive(r) }

        // 悖论值到顶：时间线自我修复
        if (rift?.paradox ?? 0) >= d.paradoxRepair { timelineRepair() }

        // 时序署突袭锚点
        if (rift?.chrono ?? 0) >= d.raidHeat {
            let open = (rift?.anchors ?? []).filter { $0.closedUntil == nil }
            if !open.isEmpty {
                let a = open[state.rng.int(open.count)]
                withRift { s in
                    if let i = s.anchors.firstIndex(where: { $0.id == a.id }) {
                        s.anchors[i].level = max(1, s.anchors[i].level - 1)
                        s.anchors[i].closedUntil = day + 20
                    }
                    s.chrono = 45
                }
                let w = riftWorld(a.world)
                // 时序署和地球上的执法机构互通消息（普通以上涨得一样多，困难和噩梦本来就难在目标更高、查得更严）
                state.enforcement = min(100, state.enforcement + 1.5 * min(1.0, difficulty.enforcementScale))
                news(LS("时序署突袭了你在{0}的 {1} 锚点：降一级，查封 20 天，地球上的执法也跟着紧了", LD(w?.name ?? a.world), w?.port(a.port)?.name ?? a.port), .bad)
                riftLog(LS("{0}的锚点被时序署突袭", LD(w?.name ?? a.world)))
            } else {
                withRift { $0.chrono = 60 }
            }
        }
    }

    /// 时间线自我修复：抹掉你在过去最大的一处产业
    private mutating func timelineRepair() {
        guard let d = riftDef else { return }
        let pastIDs = Set(d.worlds.filter(\.past).map(\.id))
        let past = (rift?.anchors ?? []).filter { pastIDs.contains($0.world) }
        withRift { s in
            s.paradox = d.paradoxAfterRepair
            s.repairs += 1
        }
        guard let a = past.max(by: { $0.level < $1.level || ($0.level == $1.level && $0.built < $1.built) }) else {
            news(LS("悖论值到顶，时间线晃了一下，好在你在过去没有产业可抹"), .warn)
            return
        }
        let w = riftWorld(a.world)
        let pname = w?.port(a.port)?.name ?? a.port
        withRift { s in
            guard let i = s.anchors.firstIndex(where: { $0.id == a.id }) else { return }
            if s.anchors[i].level <= 1 { s.anchors.remove(at: i) } else { s.anchors[i].level -= 1 }
            s.runs.removeAll { $0.world == a.world && $0.from == a.port }
        }
        news(LS("悖论值到顶，时间线自我修复：你在{0}的 {1} 锚点{2}", LD(w?.name ?? a.world), pname, a.level <= 1 ? LS("被抹掉了") : LS("降了一级")), .bad)
        riftLog(LS("时间线修复：{0}的 {1}", LD(w?.name ?? a.world), pname))
    }

    private mutating func riftArrive(_ r: RiftRun) {
        guard let d = riftDef, let w = riftWorld(r.world), let tw = riftWorld(r.toWorld), let g = w.good(r.good) else { return }
        let base = r.cost / (g.from.contains(r.from) ? 1 : d.offSourceMult)
        let sale = base * riftSaleMult(g, from: r.world, toWorld: r.toWorld, to: r.to)
        let dest = tw.port(r.to)?.name ?? r.to
        if r.smuggle && state.rng.chance(riftInterceptChance(w, toWorld: r.toWorld, to: r.to)) {
            if !state.blocked && rift?.held == nil {
                holdRun(r)
            } else {
                withRift { s in
                    s.seized += 1
                    s.chrono = min(100, s.chrono + 8)
                }
                news(LS("{0}在 {1} 扣下了 {2} 箱{3}", LD(r.future ? LS("时序署") : tw.agency), dest, r.crates, LD(g.name)), .bad)
                riftLog(LS("{0}：货被扣", dest))
            }
            return
        }
        let tax = r.smuggle ? 0 : sale * (tw.port(r.to)?.tax ?? 0.1)
        riftSold(r, net: sale - tax, extraChrono: 0)
        if r.future {
            news(LS("{0} 箱{1}在{2}的 {3} 卖了 {4}，悖论值涨了", r.crates, LD(g.name), LD(tw.name), dest, Money.format(sale)), .good)
        } else if r.smuggle {
            news(LS("{0} 箱{1}躲过{2}，在 {3} 卖了 {4}", r.crates, LD(g.name), LD(tw.agency), dest, Money.format(sale)), .good)
        } else {
            news(LS("{0} 箱{1}在 {2} 卖了 {3}，交税 {4}", r.crates, LD(g.name), dest, Money.format(sale), Money.format(tax)), .good)
        }
        riftLog(LS("{0}到港：{1}", dest, Money.format(sale - tax)))
    }

    /// 一趟货卖出去了：记营收、悖论值、时序署热度
    private mutating func riftSold(_ r: RiftRun, net: Double, extraChrono: Double) {
        guard let d = riftDef else { return }
        // 难度越高，时序署盯得越紧
        let scale = difficulty.enforcementScale
        state.cash += net
        state.totalRevenue += max(0, net)
        withRift { s in
            s.revenue += net
            s.worldRevenue[r.toWorld, default: 0] += net
            s.delivered += 1
            s.chrono = min(100, s.chrono + (d.chronoPerRun + (r.future ? d.chronoFuture : 0) + (r.smuggle ? d.chronoPerRun : 0) + extraChrono) * scale)
            if r.future { s.paradox = min(100, s.paradox + Double(r.crates) * d.paradoxPerCrate) }
        }
    }

    // MARK: 被查住的一趟货

    mutating func holdRun(_ r: RiftRun) {
        guard let w = riftWorld(r.world), let tw = riftWorld(r.toWorld), let g = w.good(r.good) else { return }
        withRift { $0.held = r }
        let bribe = (r.cost * 0.35).rounded()
        let agency = r.future ? LS("时序署") : LD(tw.agency)
        let dump = r.future ? LS("把货丢回裂隙") : LS("把货沉进海里")
        let choices = [
            ChoiceDef(label: LS("塞钱给稽查员"), effects: [EffectDef(type: "rift", value: 0)],
                      hint: LS("花 {0}，七成能放行", Money.format(bribe)), symbol: "banknote.fill"),
            ChoiceDef(label: dump, effects: [EffectDef(type: "rift", value: 1)],
                      hint: LS("货没了，人保住，热度不涨"), symbol: "water.waves"),
            ChoiceDef(label: LS("连夜硬闯"), effects: [EffectDef(type: "rift", value: 2)],
                      hint: LS("三成能冲过去，失手热度大涨"), symbol: "bolt.fill"),
        ]
        state.pending = PendingEvent(eventID: "rift:\(r.id)", title: LS("{0}查住了一趟货", agency),
                                     text: LS("{0}（{1} 年）：{2}在 {3} 拦下了你的 {4} 箱{5}。", LD(tw.name), tw.year, agency, tw.port(r.to)?.name ?? r.to, r.crates, LD(g.name)),
                                     concept: nil, choices: choices, country: nil, region: nil, cost: bribe, symbol: "hourglass")
    }

    /// 被查住的事件卡由这里结算
    mutating func resolveRiftIfNeeded(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("rift:") else { return false }
        state.pending = nil
        guard let d = riftDef, let r = rift?.held, let w = riftWorld(r.world), let tw = riftWorld(r.toWorld), let g = w.good(r.good) else {
            withRift { $0.held = nil }
            return true
        }
        withRift { $0.held = nil }
        let action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 1) : nil } ?? 1
        let base = r.cost / (g.from.contains(r.from) ? 1 : d.offSourceMult)
        let sale = base * riftSaleMult(g, from: r.world, toWorld: r.toWorld, to: r.to)
        let dest = tw.port(r.to)?.name ?? r.to

        func seized(_ heat: Double, _ text: String) {
            withRift { s in
                s.seized += 1
                s.chrono = min(100, s.chrono + heat)
            }
            state.totalSeizures += 1
            news(text, .bad)
            riftLog(LS("{0}被扣：{1} 箱{2}", dest, r.crates, LD(g.name)))
        }

        switch action {
        case 0:
            state.cash -= p.cost
            if state.rng.chance(0.7) {
                riftSold(r, net: sale, extraChrono: 6)
                news(LS("稽查员收了钱，货在 {0} 卖了 {1}", dest, Money.format(sale)), .good)
            } else { seized(18, LS("稽查员收了钱还是扣了货，时序署记下了这一笔")) }
        case 2:
            if state.rng.chance(0.3) {
                riftSold(r, net: sale, extraChrono: 14)
                news(LS("货连夜冲了过去，在 {0} 卖了 {1}", dest, Money.format(sale)), .good)
            } else {
                seized(28, LS("没冲过去：货被扣，时序署把你列进了重点名单"))
                state.enforcement = min(100, state.enforcement + 1.5 * difficulty.enforcementScale)
            }
        default:
            withRift { $0.seized += 1 }
            news(LS("你把 {0} 箱{1}处理掉了，稽查员没抓到把柄", r.crates, LD(g.name)), .warn)
            riftLog(LS("{0}：货处理掉了", dest))
        }
        return true
    }
}

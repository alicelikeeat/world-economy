import Foundation

// 《暗流》平衡测试：用一个简单的自动玩家跑很多局，统计一局能撑多少天、怎么结束。
// 用法：DARKCURRENT_RESOURCES=<资源目录> ./balance-sim [局数] [难度]

let args = CommandLine.arguments
let runs = args.count > 1 ? Int(args[1]) ?? 20 : 20
let difficulties = args.count > 2 ? [args[2]] : ["easy", "normal", "hard", "endless"]
let world = WorldData.shared
let cfg = GameConfig.shared
let router = SeaRouter(world: world)
let hqs = ["CHN", "USA", "DEU", "BRA", "IND", "NGA", "JPN", "GBR", "MEX", "IDN"]
var routeCache: [String: [GeoPoint]?] = [:]

func seaPath(_ a: String, _ b: String) -> [GeoPoint]? {
    let k = a + ">" + b
    if let c = routeCache[k] { return c }
    let p = router.route(from: a, to: b, closed: [])
    routeCache[k] = p
    return p
}

var govSeen = 0, blockedSeen = 0, choicesSeen = 0

struct Bot {
    var rng: SeededRNG
    mutating func act(_ e: inout GameEngine) {
        // 事件：选第一个选项（如果有）
        if let p = e.state.pending {
            let ok = p.choices.indices.filter { e.choiceBlockReason(p.choices[$0], in: p) == nil }
            if p.government == true { govSeen += 1; blockedSeen += p.choices.count - ok.count; choicesSeen += p.choices.count }
            e.resolvePending(choice: ok.isEmpty ? nil : ok[Int(rng.next() % UInt64(ok.count))])
            if e.state.pending != nil { e.state.pending = nil }
        }
        // 气泡
        for b in e.state.bubbles { _ = e.collectBubble(b.id) }
        // 升级：最便宜的可买项，不选「全面合规」
        let ups = cfg.upgrades.filter { e.upgradeStatus($0).available && ($0.effects["noSmuggling"] ?? 0) == 0 }.sorted { $0.cost < $1.cost }
        if let u = ups.first { e.buy(u.id) }
        // 开航线：每天最多一条
        let origins = e.origins
        let served = Set(e.state.routes.map(\.dest))
        let targets = world.countries.filter { !served.contains($0.id) && !origins.contains($0.id) }.sorted { $0.gdp > $1.gdp }.prefix(25)
        if e.state.routes.count < 40, e.state.cash > e.openCost(.sea) + 6, let d = targets.randomElement(using: &rng) {
            let o = origins.randomElement(using: &rng) ?? e.state.hq
            let goods = Array(e.state.unlockedGoods)
            let g = goods.randomElement(using: &rng) ?? "electronics"
            let smuggle = rng.next() % 2 == 0
            let bothPorts = world.country(o)?.port != nil && d.port != nil
            if rng.next() % 3 == 0, e.landPath(from: o, to: d.id) != nil {
                e.openRoute(origin: o, dest: d.id, mode: .land, goodID: g, smuggling: smuggle, seaPath: nil, closed: [], chokepoints: [])
            } else if bothPorts, let p = seaPath(o, d.id) {
                e.openRoute(origin: o, dest: d.id, mode: .sea, goodID: g, smuggling: smuggle, seaPath: p, closed: [], chokepoints: router.chokepointsOn(p))
            } else if e.state.cash > e.openCost(.air) + 6 {
                e.openRoute(origin: o, dest: d.id, mode: .air, goodID: g, smuggling: smuggle, seaPath: nil, closed: [], chokepoints: [])
            }
        }
        // 监管：哪个部门到了 3 级就疏通一下
        for (c, _) in e.oversightHotspots.prefix(3) {
            for a in Agency.allCases where e.oversightLevel(c, a) >= 3 && e.canEase(c, a) == nil { _ = e.ease(c, a); break }
        }
        // 主角：被围时转移或假死，有钱就建安全屋，偶尔行善
        if let d = e.daysUntilCaptured, d < 25 {
            let spots = e.state.safehouses.map(\.country) + e.origins
            if let t = spots.first(where: { e.canMove(to: $0) == nil }) { _ = e.moveAgent(to: t) }
            else if e.canFakeDeath == nil { _ = e.fakeDeath() }
        }
        if e.state.cash > e.safehouseCost * 4, let c = e.origins.first(where: { e.canBuildSafehouse($0) == nil }) { _ = e.buildSafehouse(c) }
        if e.state.cash > 80, rng.next() % 20 == 0, let c = world.countries.randomElement(using: &rng), e.canHelp(c.id) == nil { _ = e.help(c.id) }
    }
}

extension SeededRNG: RandomNumberGenerator {}

print("daysPerSecond(app) = see GameController; max days 4000")
for diff in difficulties {
    var days: [Int] = [], outcomes: [String: Int] = [:]
    for r in 0..<runs {
        let seed = UInt64(1000 + r * 7919)
        let endless = diff == "endless"
        var e = GameEngine.newGame(world: world, cfg: cfg, hq: hqs[r % hqs.count], difficultyID: endless ? "normal" : diff, seed: seed, weekly: nil, endless: endless)
        e.state.seenTutorial = true
        var bot = Bot(rng: SeededRNG(seed: seed ^ 0xABCDEF))
        var firstBranch = -1, level2 = -1, maxAlert = 0.0
        while !e.state.outcome.isOver && e.state.day < 4000 {
            bot.act(&e)
            e.advance(1)
            if firstBranch < 0 && e.countriesAtTarget >= 2 { firstBranch = e.state.dayInt }
            if level2 < 0 && e.agent.huntLevel >= 2 { level2 = e.state.dayInt }
            maxAlert = max(maxAlert, e.state.countries.map(\.alert).max() ?? 0)
        }
        let o = e.state.outcome.isOver ? "\(e.state.outcome)" : "timeout"
        outcomes[o, default: 0] += 1
        days.append(e.state.dayInt)
        print(String(format: "%@ #%02d hq=%@ end=%@ day=%d cash=%.0f nw=%.0f branches=%d/%d enf=%.0f hunt=%d fakeDeaths=%d firstBranch=%d hunt2=%d gov=%d maxAlert=%.0f routes=%d land=%d oversightTop=%d",
                     diff, r, e.state.hq, o, e.state.dayInt, e.state.cash, e.netWorth, e.countriesAtTarget, e.difficulty.targetCountries,
                     e.state.enforcement, e.agent.huntLevel, e.agent.fakeDeaths, firstBranch, level2, e.state.governmentEvents ?? 0, maxAlert, e.state.routes.count, e.state.routes.filter { $0.mode == .land }.count, e.oversightHotspots.first?.total ?? 0))
    }
    let s = days.sorted()
    print("== \(diff): gov cards \(govSeen), blocked choices \(blockedSeen)/\(choicesSeen)")
    govSeen = 0; blockedSeen = 0; choicesSeen = 0
    print("== \(diff): median day \(s[s.count / 2]), min \(s.first!), max \(s.last!), outcomes \(outcomes)")
}

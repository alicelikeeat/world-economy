import Foundation

// 《暗流》平衡测试：用一个简单的自动玩家跑很多局，统计一局能撑多少天、怎么结束。
// 用法：DARKCURRENT_RESOURCES=<资源目录> ./balance-sim [局数] [难度]

let args = CommandLine.arguments
let runs = args.count > 1 ? Int(args[1]) ?? 20 : 20
if args.count > 2 && args[2] == "space" {
    runSpaceBalance(runs: runs)
    exit(0)
}
if args.count > 2 && args[2] == "rift" {
    runRiftBalance(runs: runs)
    exit(0)
}
let difficulties = args.count > 2 ? [args[2]] : ["easy", "normal", "hard", "nightmare", "endless", "spectator", "spectator-ai1", "spectator-ai5", "spectator-rubber", "contraband"]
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

var govSeen = 0, blockedSeen = 0, choicesSeen = 0, chasesSeen = 0, chaseEscaped = 0
var nFounded = 0, nDefaults = 0, nLiq = 0, nAIDef = 0, nAILiq = 0, nBought = 0

extension SeededRNG: RandomNumberGenerator {}

print("daysPerSecond(app) = see GameController; max days 4000")
for diff in difficulties {
    var days: [Int] = [], outcomes: [String: Int] = [:]
    var nationRuns = 0, nationDays: [Int] = [], recognized: [Int] = [], rivalNationsSeen = 0, conflicts = 0, fallen = 0
    for r in 0..<runs {
        let seed = UInt64(1000 + r * 7919)
        let endless = diff == "endless"
        var e = GameEngine.newGame(world: world, cfg: cfg, hq: hqs[r % hqs.count], difficultyID: (endless || diff.hasPrefix("spectator") || diff == "contraband") ? "normal" : diff, seed: seed, weekly: nil, endless: endless, spectator: diff.hasPrefix("spectator"),
                                   startOptions: diff == "spectator-ai1" ? ["ai1", "pilot3"] : diff == "spectator-ai5" ? ["ai5", "pilot3"] : diff == "spectator-rubber" ? ["rubber"] : [])
        e.state.seenTutorial = true
        // 玩家模式的局：让 AI 代管全部事务
        if !e.state.isSpectator { e.state.autoManage = AutoManage(on: true, scope: AutoManage.areas.map(\.id)) }
        var bot = AutoPilot(seed: seed ^ 0xABCDEF)
        bot.contraband = diff == "contraband"
        var firstBranch = -1, level2 = -1, maxAlert = 0.0, foundedDay = -1
        while !e.state.outcome.isOver && e.state.day < 4000 {
            if let p = e.state.pending, p.government == true {
                let ok = p.choices.indices.filter { e.choiceBlockReason(p.choices[$0], in: p) == nil }
                govSeen += 1; blockedSeen += p.choices.count - ok.count; choicesSeen += p.choices.count
            }
            if e.state.chase != nil {
                chasesSeen += 1
                let c = e.safestChaseChoice(); e.resolveChase(exitID: c.exitID, detour: c.detour)
                if e.state.chase?.result?.escaped == true { chaseEscaped += 1 }
                e.endChase()
                if e.state.outcome.isOver { break }
            }
            if let r = bot.act(&e), let p = seaPath(r.origin, r.dest) {
                e.openRoute(origin: r.origin, dest: r.dest, mode: .sea, goodID: r.goodID, smuggling: r.smuggling, seaPath: p, closed: [], chokepoints: router.chokepointsOn(p))
            }
            e.advance(1)
            if firstBranch < 0 && e.countriesAtTarget >= 2 { firstBranch = e.state.dayInt }
            if level2 < 0 && e.agent.huntLevel >= 2 { level2 = e.state.dayInt }
            maxAlert = max(maxAlert, e.state.countries.map(\.alert).max() ?? 0)
            if foundedDay < 0, let n = e.myNation { foundedDay = n.foundedDay }
        }
        let o = e.state.outcome.isOver ? "\(e.state.outcome)" : "timeout"
        if foundedDay >= 0 { nationRuns += 1; nationDays.append(foundedDay) }
        if let n = e.myNation { recognized.append(n.recognized.count); conflicts += n.conflicts }
        rivalNationsSeen += e.rivalNations.count
        fallen += e.nationWorld.fallen.count
        print("  nation \(diff) #\(r): founded=\(foundedDay) \(e.myNation.map { "\($0.name)/\($0.method) rec=\($0.recognized.count) san=\($0.sanctions.count) sup=\(Int($0.support)) treas=\(Int($0.treasury)) units=\(e.totalUnits) conf=\($0.conflicts)/\($0.conflictsWon)" } ?? "-") rivalNations=\(e.rivalNations.count) fallen=\(e.nationWorld.fallen.count)")
        // 1.18 国家经营
        let ns = e.nationStats
        nFounded += ns.founded; nDefaults += ns.defaults; nLiq += ns.liquidations; nAIDef += ns.aiDefaults; nAILiq += ns.aiLiquidations; nBought += ns.bought
        print("  econ \(diff) #\(r): \(e.myEcon.map { "rating=\(e.ratingName($0.rating)) debt=\(Int(e.nationDebt)) pop=\(Int($0.population)) firms=\($0.firms) parks=\($0.parks.map { "\($0.kind)\($0.level)" }.joined(separator: ",")) cur=\($0.currency) infl=\(String(format: "%.1f", $0.inflation)) gross=\(String(format: "%.2f", e.nationGross)) spend=\(String(format: "%.2f", e.budgetSpend))" } ?? "-") founded=\(ns.founded) defaults=\(ns.defaults) liq=\(ns.liquidations) aiDef=\(ns.aiDefaults) aiLiq=\(ns.aiLiquidations) bought=\(ns.bought)")
        outcomes[o, default: 0] += 1
        days.append(e.state.dayInt)
        let fl = e.flow
        print(String(format: "  flow %@ #%02d: batches=%d stock=%d/%.0f unsold=%.0f fees=%.0f recovered=%.0f expired=%.0f revenue=%.0f jammed=%d", diff, r, fl.batches.count, fl.stock.count, e.stockValue(), fl.unsoldValue, fl.feesPaid, fl.recovered, fl.expiredValue, e.state.totalRevenue, e.customsPoints.filter { $0.jammed }.count))
        let bw = e.baseWorld
        print(String(format: "  bases %@ #%02d: bases=%d bossed=%d levels=%d earned=%.0f paid=%.0f treasury=%.0f contacts=%d arrested=%d defected=%d turf=%d/%d rivalBases=%d", diff, r, bw.bases.count, bw.bases.filter { $0.boss != nil }.count, bw.bases.reduce(0) { $0 + $1.level }, bw.bases.reduce(0) { $0 + $1.earned }, bw.bases.reduce(0) { $0 + $1.paid }, bw.bases.reduce(0) { $0 + $1.treasury }, bw.bases.reduce(0) { $0 + $1.contacts.count }, bw.arrested, bw.defected, bw.turfWon, bw.turfLost, bw.rivalBases.count))
        print(String(format: "%@ #%02d hq=%@ end=%@ day=%d cash=%.0f nw=%.0f branches=%d/%d enf=%.0f hunt=%d fakeDeaths=%d firstBranch=%d hunt2=%d gov=%d maxAlert=%.0f routes=%d land=%d oversightTop=%d houses=%d fac=%d ops=%d port=%.0f rivals=%d/%d/%d/%d winner=%@ rivalTop=%.0f/%d ach=%@ wanted=%d/%d war=%d deals=%d bribes=%d lost=%d taxSaved=%.0f alien=%d",
                     diff, r, e.state.hq, o, e.state.dayInt, e.state.cash, e.netWorth, e.countriesAtTarget, e.difficulty.targetCountries,
                     e.state.enforcement, e.agent.huntLevel, e.agent.fakeDeaths, firstBranch, level2, e.state.governmentEvents ?? 0, maxAlert, e.state.routes.count, e.state.routes.filter { $0.mode == .land }.count, e.oversightHotspots.first?.total ?? 0,
                     e.state.safehouses.count, e.facilities.count, e.activeOperatives.count, e.portfolioValue, e.rivalsAlive.count, e.rivals.filter { $0.relation == .acquired }.count, e.rivals.filter { $0.relation == .destroyed }.count, e.rivals.count, e.state.winnerName ?? "-", e.rivalsAlive.map { e.rivalValuation($0) }.max() ?? 0, e.rivalsAlive.map { e.rivalShare($0) }.max() ?? 0,
                     e.ex.earned.joined(separator: ","), e.ex.wanted ? 1 : 0, e.ex.stats.wantedDays, e.ex.stats.warDeliveries, e.ex.stats.dealsSigned.count, e.ex.stats.bribes, e.ex.stats.piracyLosses, e.ex.stats.taxSaved, e.ex.alienTrades))
    }
    let s = days.sorted()
    print("== \(diff): gov cards \(govSeen), blocked choices \(blockedSeen)/\(choicesSeen), chases \(chaseEscaped)/\(chasesSeen) escaped")
    govSeen = 0; blockedSeen = 0; choicesSeen = 0; chasesSeen = 0; chaseEscaped = 0
    print("== \(diff): econ founded \(nFounded), defaults \(nDefaults), liquidations \(nLiq), AI defaults \(nAIDef), AI liquidations \(nAILiq), auctions bought \(nBought)")
    nFounded = 0; nDefaults = 0; nLiq = 0; nAIDef = 0; nAILiq = 0; nBought = 0
    print("== \(diff): nations \(nationRuns)/\(runs) founded (days \(nationDays.sorted())), recognized \(recognized.sorted()), conflicts \(conflicts), rival nations \(rivalNationsSeen), fallen \(fallen)")
    print("== \(diff): median day \(s[s.count / 2]), min \(s.first!), max \(s.last!), outcomes \(outcomes)")
}

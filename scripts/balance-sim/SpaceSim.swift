import Foundation

// 1.14 太空篇的胜率模拟：用 spaceAutoStep 这个简单的太空玩家跑很多局。
// 用法：DARKCURRENT_RESOURCES=<资源目录> ./balance-sim [局数] space

func runSpaceBalance(runs: Int) {
    // 1.16：先跑完整版，再跑一遍对照（测试玩家不建国、不走直达，AI 商会也不建国）
    // 1.17：只跑「AI 全托管」一组，和玩家打开 AI 代管一样
    for variant in ["autopilot"] {
        SpaceSimFlags.botStates = true
        SpaceSimFlags.botInter = true
        SpaceSimFlags.aiStates = true
        print("##### variant \(variant)")
        runSpaceVariant(runs: runs, tag: variant)
    }
    runPlanetLong(runs: max(4, runs / 2))
}

/// 1.19：星球国家的账跑长一点（赢了也继续到第 900 天），看违约、清算和分红
func runPlanetLong(runs: Int) {
    let world = WorldData.shared, cfg = GameConfig.shared
    let sites = ["USA", "CHN", "FRA", "IND", "JPN", "BRA", "RUS", "NZL"]
    var total = PlanetStats(), mine = 0, ports = 0, ratings: [Int] = []
    for r in 0..<runs {
        let seed = UInt64(5000 + r * 7919)
        var pilot = ChapterPilot(seed: seed, world: world)
        var e = GameEngine.newGame(world: world, cfg: cfg, hq: sites[r % sites.count], difficultyID: "normal",
                                   seed: seed, weekly: nil, startOptions: ["space", "prestige60"])
        e.state.seenTutorial = true
        e.state.autoManage = AutoManage(on: true, scope: AutoManage.areas.map(\.id))
        while e.state.day < 900 {
            pilot.step(&e)
            if e.state.outcome == .won { e.state.outcome = .playing; e.state.endDay = nil }
            if e.state.outcome.isOver { break }
        }
        let st = e.planetStats
        total.founded += st.founded; total.defaults += st.defaults; total.liquidations += st.liquidations
        total.aiDefaults += st.aiDefaults; total.aiLiquidations += st.aiLiquidations; total.bought += st.bought; total.dividends += st.dividends
        let my = e.myPlanetStates.compactMap { n in n.econ.map { "\(n.body):t\(Int($0.treasury)) r\(e.ratingName($0.rating)) p\($0.port) d\(Int(e.planetDebt($0))) lv\($0.level)" } }
        mine += my.count
        ports += e.myPlanetStates.compactMap { $0.econ?.port }.reduce(0, +)
        ratings += e.myPlanetStates.compactMap { $0.econ?.rating }
        let ai = e.spaceNations.filter { !$0.mine }.compactMap { n in n.aiEcon.map { "\(n.body):\($0.style) t\(Int($0.treasury)) d\(Int($0.debt)) r\($0.rating)\($0.distressUntil != nil ? " D" : "")" } }
        print("  planet #\(r) day=\(e.state.dayInt) end=\(e.state.outcome) founded=\(st.founded) def=\(st.defaults) liq=\(st.liquidations) aiDef=\(st.aiDefaults) aiLiq=\(st.aiLiquidations) bought=\(st.bought) div=\(Int(st.dividends)) mine=[\(my.joined(separator: " "))] ai=[\(ai.joined(separator: " "))]")
    }
    print("== planet long normal x\(runs): founded \(total.founded), my defaults \(total.defaults), my liquidations \(total.liquidations), ai defaults \(total.aiDefaults), ai liquidations \(total.aiLiquidations), auctions bought \(total.bought), dividends \(Int(total.dividends)), nations alive \(mine), ports \(ports), ratings \(ratings.sorted())")
}

func runSpaceVariant(runs: Int, tag: String) {
    let world = WorldData.shared, cfg = GameConfig.shared
    let sites = ["USA", "CHN", "FRA", "IND", "JPN", "BRA", "RUS", "NZL"]
    for diff in ["easy", "normal", "hard", "nightmare"] {
        var wins = 0, days: [Int] = [], outcomes: [String: Int] = [:]
        for r in 0..<runs {
            let seed = UInt64(2000 + r * 7919)
            var pilot = ChapterPilot(seed: seed, world: world)
            var e = GameEngine.newGame(world: world, cfg: cfg, hq: sites[r % sites.count], difficultyID: diff,
                                       seed: seed, weekly: nil, startOptions: ["space", "prestige60"])
            e.state.seenTutorial = true
            // 1.17：AI 全托管（地球和篇章的事都交给 AI），和玩家在游戏里打开 AI 代管一样
            e.state.autoManage = AutoManage(on: true, scope: AutoManage.areas.map(\.id))
            var firstPost = -1, bodies2 = -1
            while !e.state.outcome.isOver && e.state.day < 2500 {
                pilot.step(&e)
                if firstPost < 0 && !(e.space?.outposts.isEmpty ?? true) { firstPost = e.state.dayInt }
                if bodies2 < 0 && e.spaceGoalBodies >= 2 { bodies2 = e.state.dayInt }
            }
            let o = e.state.outcome.isOver ? "\(e.state.outcome)" : "timeout"
            outcomes[o, default: 0] += 1
            if e.state.outcome == .won { wins += 1; days.append(e.state.dayInt) }
            let s = e.space
            let lv = (s?.outposts ?? []).map { "\($0.colony):\($0.level)" }.joined(separator: ",")
            print(String(format: "space %@ #%02d site=%@ end=%@ day=%d goal=%d/%d bodies=%d/%d rev=%.0f/%.0f cash=%.0f nw=%.0f landed=%d seized=%d pad=%d boons=%d enf=%.0f firstPost=%d bodies2=%d posts=%@ states=%@",
                         diff, r, e.state.hq, o, e.state.dayInt, e.spaceGoalOutposts.count, e.spaceWinColonies, e.spaceGoalBodies, e.spaceWinBodies,
                         s?.revenue ?? 0, e.spaceRevenueTarget, e.state.cash, e.netWorth, s?.landed ?? 0, s?.seized ?? 0, s?.padLevel ?? 0, s?.boons.count ?? 0,
                         e.state.enforcement, firstPost, bodies2, lv, e.spaceNations.map { "\($0.body):\($0.mine ? "me" : "ai")\($0.treaty ? "+t" : "")" }.joined(separator: ",")))
        }
        let s = days.sorted()
        print("== space \(tag) \(diff): wins \(wins)/\(runs), win days \(s), median \(s.isEmpty ? -1 : s[s.count / 2]), outcomes \(outcomes)")
    }
}

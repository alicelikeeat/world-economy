import Foundation

// 1.14 太空篇的胜率模拟：用 spaceAutoStep 这个简单的太空玩家跑很多局。
// 用法：DARKCURRENT_RESOURCES=<资源目录> ./balance-sim [局数] space

func runSpaceBalance(runs: Int) {
    // 1.16：先跑完整版，再跑一遍对照（测试玩家不建国、不走直达，AI 商会也不建国）
    for variant in ["full", "plain"] {
        SpaceSimFlags.botStates = variant == "full"
        SpaceSimFlags.botInter = variant == "full"
        SpaceSimFlags.aiStates = variant == "full"
        print("##### variant \(variant)")
        runSpaceVariant(runs: runs, tag: variant)
    }
}

func runSpaceVariant(runs: Int, tag: String) {
    let world = WorldData.shared, cfg = GameConfig.shared
    let sites = ["USA", "CHN", "FRA", "IND", "JPN", "BRA", "RUS", "NZL"]
    for diff in ["easy", "normal", "hard", "nightmare"] {
        var wins = 0, days: [Int] = [], outcomes: [String: Int] = [:]
        for r in 0..<runs {
            let seed = UInt64(2000 + r * 7919)
            var e = GameEngine.newGame(world: world, cfg: cfg, hq: sites[r % sites.count], difficultyID: diff,
                                       seed: seed, weekly: nil, startOptions: ["space", "prestige60"])
            e.state.seenTutorial = true
            // 和地球上的平衡测试一样：地球那边的事务交给 AI 代管
            e.state.autoManage = AutoManage(on: true, scope: AutoManage.areas.map(\.id))
            var firstPost = -1, bodies2 = -1
            while !e.state.outcome.isOver && e.state.day < 2500 {
                e.spaceAutoStep()
                e.advance(0.5)
                if let p = e.state.pending {
                    // 太空事件卡选「硬闯」，其他事件卡选第一个能选的
                    let pick = p.eventID.hasPrefix("space:") ? 2 : (p.choices.indices.first { e.choiceBlockReason(p.choices[$0], in: p) == nil })
                    e.resolvePending(choice: p.choices.isEmpty ? nil : pick)
                }
                if e.state.chase != nil {
                    let c = e.safestChaseChoice()
                    e.resolveChase(exitID: c.exitID, detour: c.detour)
                    e.endChase()
                }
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

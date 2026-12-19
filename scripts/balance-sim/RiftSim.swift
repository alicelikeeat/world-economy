import Foundation

// 1.15 多重宇宙篇的胜率模拟：用 riftAutoStep 这个简单的玩家跑很多局。
// 用法：DARKCURRENT_RESOURCES=<资源目录> ./balance-sim [局数] rift

func runRiftBalance(runs: Int) {
    let world = WorldData.shared, cfg = GameConfig.shared
    let sites = ["USA", "CHN", "FRA", "IND", "JPN", "BRA", "RUS", "NZL"]
    for diff in ["easy", "normal", "hard", "nightmare"] {
        var wins = 0, days: [Int] = [], outcomes: [String: Int] = [:]
        for r in 0..<runs {
            let seed = UInt64(3000 + r * 7919)
            var e = GameEngine.newGame(world: world, cfg: cfg, hq: sites[r % sites.count], difficultyID: diff,
                                       seed: seed, weekly: nil, startOptions: ["rift", "prestige60"])
            e.state.seenTutorial = true
            e.state.autoManage = AutoManage(on: true, scope: AutoManage.areas.map(\.id))
            var all3 = -1, maxParadox = 0.0
            while !e.state.outcome.isOver && e.state.day < 2500 {
                e.riftAutoStep()
                e.advance(0.5)
                if let p = e.state.pending {
                    // 被查住的货选「塞钱」，其他事件卡选第一个能选的
                    let pick = p.eventID.hasPrefix("rift:") ? 0 : (p.choices.indices.first { e.choiceBlockReason(p.choices[$0], in: p) == nil })
                    e.resolvePending(choice: p.choices.isEmpty ? nil : pick)
                }
                if e.state.chase != nil {
                    let c = e.safestChaseChoice()
                    e.resolveChase(exitID: c.exitID, detour: c.detour)
                    e.endChase()
                }
                if all3 < 0 && (e.riftDef?.worlds ?? []).allSatisfy({ !e.anchors(in: $0.id).isEmpty }) { all3 = e.state.dayInt }
                maxParadox = max(maxParadox, e.rift?.paradox ?? 0)
            }
            let o = e.state.outcome.isOver ? "\(e.state.outcome)" : "timeout"
            outcomes[o, default: 0] += 1
            if e.state.outcome == .won { wins += 1; days.append(e.state.dayInt) }
            let s = e.rift
            let lv = (s?.anchors ?? []).map { "\($0.world.prefix(4)).\($0.port):\($0.level)" }.joined(separator: ",")
            let wr = (s?.worldRevenue ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key.prefix(4))=\(Int($0.value))" }.joined(separator: ",")
            print(String(format: "rift %@ #%02d site=%@ end=%@ day=%d worlds=%d/%d rev=%.0f/%.0f cash=%.0f nw=%.0f delivered=%d seized=%d repairs=%d echoes=%d paradox=%.0f max=%.0f chrono=%.0f enf=%.0f all3=%d anchors=%@ wrev=%@",
                         diff, r, e.state.hq, o, e.state.dayInt, e.riftGoalWorlds, e.riftWorldCount, s?.revenue ?? 0, e.riftRevenueTarget,
                         e.state.cash, e.netWorth, s?.delivered ?? 0, s?.seized ?? 0, s?.repairs ?? 0, s?.echoes.count ?? 0,
                         s?.paradox ?? 0, maxParadox, s?.chrono ?? 0, e.state.enforcement, all3, lv, wr))
        }
        let s = days.sorted()
        print("== rift \(diff): wins \(wins)/\(runs), win days \(s), median \(s.isEmpty ? -1 : s[s.count / 2]), outcomes \(outcomes)")
    }
}

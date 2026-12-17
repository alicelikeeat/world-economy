import Foundation

// MARK: - 1.9 AI 强度
// 每个对手集团有自己的档位（新手到传奇），旁观时暗流 AI 也有。
// 档位可以随时调；动态平衡会悄悄扶一把落后的、压一压领头的，让比赛更胶着。
// 普通模式里把对手调低算作弊：这一局不上排行榜、不拿勋章。

extension GameEngine {

    var aiDef: AILevelsDef? { cfg.aiLevels }
    var aiLevels: [AILevelDef] { aiDef?.levels ?? [] }

    var defaultAILevel: Int {
        aiDef?.defaults[state.isSpectator ? "spectator" : state.difficultyID] ?? 2
    }

    func rivalLevel(_ r: RivalGroup) -> Int { r.level ?? defaultAILevel }
    func rivalLevelDef(_ r: RivalGroup) -> AILevelDef? { aiDef?.level(rivalLevel(r)) }
    var pilotLevel: Int { state.pilotLevel ?? (aiDef?.defaults["spectator"] ?? 3) }
    var pilotLevelDef: AILevelDef? { aiDef?.level(pilotLevel) }
    var rubberBandOn: Bool { state.rubberBand == true }

    /// 对手每天用的倍数（没有配置时都是 1）
    func aiMult(_ r: RivalGroup, _ key: KeyPath<AILevelDef, Double>) -> Double {
        rivalLevelDef(r)?[keyPath: key] ?? 1
    }

    /// 动态平衡：领头的打个折，垫底的加把劲（每天算一次存起来，免得估值和收入互相调用）
    func rubberFactor(_ id: String) -> Double { rubberBandOn ? (state.rubber?[id] ?? 1) : 1 }

    mutating func updateRubber() {
        guard rubberBandOn, let d = aiDef else { state.rubber = nil; return }
        var vals: [(String, Double)] = rivalsAlive.map { ($0.id, rivalValuation($0)) }
        if !state.outcome.isOver { vals.append(("me", netWorth)) }
        vals.sort { $0.1 > $1.1 }
        var out: [String: Double] = [:]
        for (i, v) in vals.enumerated() {
            let t = vals.count > 1 ? Double(i) / Double(vals.count - 1) : 0
            out[v.0] = d.rubberLeader + (d.rubberLast - d.rubberLeader) * t
        }
        state.rubber = out
    }

    /// 旁观时暗流 AI 的档位通过「被动收入」体现：会经营的 AI 钱生得更快
    func pilotEffect(_ key: String) -> Double {
        guard state.isSpectator, key == "passive", let lv = pilotLevelDef else { return 0 }
        return (lv.income - 1) + (rubberFactor("me") - 1)
    }

    /// 当前领头的是谁（旁观时包括暗流）
    var leaderName: String? {
        standings.filter(\.alive).max { $0.value < $1.value }?.name
    }

    // MARK: 调档

    mutating func setRivalLevel(_ id: String, _ level: Int) {
        guard let r = rival(id), (1...5).contains(level) else { return }
        let old = rivalLevel(r)
        guard old != level else { return }
        rivalUpdate(id) { $0.level = level }
        let name = aiDef?.level(level).name ?? "\(level)"
        if !state.isSpectator && level < old { markLowered() }
        news(LS("{0}的强度调成了「{1}」", r.name, name), .info)
    }

    mutating func setAllRivalLevels(_ level: Int) {
        guard (1...5).contains(level) else { return }
        let lowered = rivalsAlive.contains { rivalLevel($0) > level }
        if var rs = state.rivals {
            for i in rs.indices { rs[i].level = level }
            state.rivals = rs
        }
        if !state.isSpectator && lowered { markLowered() }
        news(LS("所有对手的强度都调成了「{0}」", aiDef?.level(level).name ?? "\(level)"), .info)
    }

    mutating func setPilotLevel(_ level: Int) {
        guard state.isSpectator, (1...5).contains(level), level != pilotLevel else { return }
        state.pilotLevel = level
        news(LS("暗流 AI 的强度调成了「{0}」", aiDef?.level(level).name ?? "\(level)"), .info)
    }

    mutating func setRubberBand(_ on: Bool) {
        guard rubberBandOn != on else { return }
        state.rubberBand = on
        news(on ? LS("动态平衡开了：落后的会被扶一把，领头的跑得慢一点") : LS("动态平衡关了，各凭本事"), .info)
        if on && !state.isSpectator { markLowered() }
    }

    private mutating func markLowered() {
        if state.aiLowered != true {
            state.aiLowered = true
            state.cheated = true
            news(LS("你调低了对手，这一局不再上排行榜，也不拿勋章"), .warn)
        }
    }

    // MARK: 势头和解说

    /// 每十天看一次谁在冲、谁在掉，领头的换了没有
    mutating func aiCommentaryDaily() {
        guard state.dayInt % 10 == 0, let d = aiDef else { return }
        if var rs = state.rivals {
            for i in rs.indices where rs[i].relation == .rival || rs[i].relation == .allied {
                let v = rivalValuation(rs[i])
                if let from = rs[i].trendFrom, from > 1 {
                    let t = (v - from) / from
                    rs[i].trend = t
                    if t >= d.surge && state.dayInt > 60 { news(LS("{0}势头正猛，十天涨了 {1}%", rs[i].name, Int(t * 100)), .info) }
                    else if t <= -d.surge && state.dayInt > 60 { news(LS("{0}一路下滑，十天跌了 {1}%", rs[i].name, Int(-t * 100)), .info) }
                }
                rs[i].trendFrom = v
            }
            state.rivals = rs
        }
        let me = netWorth
        if let from = state.pilotTrendFrom, from > 1 { state.pilotTrend = (me - from) / from }
        state.pilotTrendFrom = me
        if let lead = leaderName {
            if let old = state.lastLeader, old != lead, state.dayInt > 60 {
                news(state.isSpectator ? LS("领先易主：{0}超过了{1}", lead, old) : LS("排名变了：现在领头的是{0}", lead), state.isSpectator ? .warn : .info)
            }
            state.lastLeader = lead
        }
    }

    /// 起手时按开局选项定档（ai<n> 给对手，pilot<n> 给旁观时的暗流）
    mutating func applyAIOptions(_ options: [String]) {
        for o in options {
            if o.hasPrefix("ai"), let n = Int(o.dropFirst(2)), (1...5).contains(n), var rs = state.rivals {
                for i in rs.indices { rs[i].level = n }
                state.rivals = rs
            } else if o.hasPrefix("pilot"), let n = Int(o.dropFirst(5)), (1...5).contains(n) {
                state.pilotLevel = n
            } else if o == "rubber" {
                state.rubberBand = true
            }
        }
        // 普通模式开局就把对手调得比难度低，也算作弊
        if !state.isSpectator, let lv = state.rivals?.compactMap(\.level).min(), lv < defaultAILevel {
            state.aiLowered = true
            state.cheated = true
        }
        if !state.isSpectator && state.rubberBand == true { state.aiLowered = true; state.cheated = true }
    }
}

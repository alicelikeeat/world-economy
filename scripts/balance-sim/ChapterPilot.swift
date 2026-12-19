import Foundation

// 1.17：篇章的胜率模拟改成「AI 全托管」：和玩家在游戏里打开 AI 代管一样，
// 地球那边的航线、升级、代理人、事件和追击，太空篇和多重宇宙篇的生意，全部交给 AutoPilot。

struct ChapterPilot {
    var bot: AutoPilot
    let router: SeaRouter
    var cache: [String: [GeoPoint]?] = [:]

    init(seed: UInt64, world: WorldData) {
        bot = AutoPilot(seed: seed ^ 0xC4A9)
        router = ChapterPilot.sharedRouter
    }

    static let sharedRouter = SeaRouter(world: WorldData.shared)

    private mutating func path(_ a: String, _ b: String) -> [GeoPoint]? {
        let k = a + ">" + b
        if let c = cache[k] { return c }
        let p = router.route(from: a, to: b, closed: [])
        cache[k] = p
        return p
    }

    /// 走半天：先让 AI 做决定，再推进时间
    mutating func step(_ e: inout GameEngine) {
        if let r = bot.act(&e), let p = path(r.origin, r.dest) {
            e.openRoute(origin: r.origin, dest: r.dest, mode: .sea, goodID: r.goodID, smuggling: r.smuggling, seaPath: p, closed: [], chokepoints: router.chokepointsOn(p))
        }
        e.advance(0.5)
        // AI 代管以外万一还卡着的东西
        if let p = e.state.pending, !p.choices.isEmpty {
            let pick = p.choices.indices.first { e.choiceBlockReason(p.choices[$0], in: p) == nil }
            e.resolvePending(choice: pick)
        } else if e.state.pending != nil { e.resolvePending(choice: nil) }
        if e.state.chase != nil {
            let c = e.safestChaseChoice()
            e.resolveChase(exitID: c.exitID, detour: c.detour)
            e.endChase()
        }
    }
}

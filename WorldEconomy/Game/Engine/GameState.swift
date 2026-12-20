import Foundation

// MARK: - 游戏状态（可存档）
// 纯数据，不依赖界面。存档带版本号，以后改结构时在 GameSave.migrate 里升级旧存档。

/// 可复现的随机数（SplitMix64），同一个种子每次结果一样，用于每周挑战
struct SeededRNG: Codable, Hashable {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func double() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func chance(_ p: Double) -> Bool { double() < p }
    mutating func int(_ n: Int) -> Int { n <= 0 ? 0 : Int(next() % UInt64(n)) }

    mutating func weighted<T>(_ items: [(T, Double)]) -> T? {
        let total = items.reduce(0) { $0 + max(0, $1.1) }
        guard total > 0 else { return nil }
        var r = double() * total
        for (item, w) in items {
            r -= max(0, w)
            if r <= 0 { return item }
        }
        return items.last?.0
    }
}

struct CountryEcon: Codable, Hashable {
    var population: Double
    var gdpPerCapita: Double
    var tariff: Double
    var tradeShare: Double
    /// 真实 GDP 增速（%），股市指数的长期走势跟着它
    var growth: Double? = nil
    var gdp: Double { population * gdpPerCapita }
}

struct CountryState: Codable, Hashable {
    var penetration: Double = 0
    var alert: Double = 0
    var smuggleShare: Double = 0      // 最近运到这里的货里走私的比例
    var milestones: Int = 0           // 1 = 10%，2 = 30%，4 = 60%
    var alertLevel: Int = 0           // 已经播报过的警觉等级
    var joinedEnforcement = false
    var revenue: Double = 0
    var deliveries: Int = 0
    var seizures: Int = 0
    var oversight: [Double]? = nil    // 当地警察、海关、税务、情报四个部门的监管力度（0…5）
    var oversightLevels: [Int]? = nil // 已经播报过的等级
    var easedDay: Int? = nil          // 上次疏通监管的日子
}

struct RouteState: Codable, Identifiable, Hashable {
    var id: Int
    var origin: String
    var dest: String
    var mode: TransportMode
    var goodID: String
    var smuggling: Bool
    var path: [GeoPoint]              // 已加密的路径点
    var lengthKm: Double
    var progress: Double = 0          // 0…1
    var outbound = true
    var trips = 0
    var profit: Double = 0
    var seized = 0
    var lastResult: String? = nil
    var chokepoints: [String] = []    // 路径经过的海峡
    var closedAtCompute: [String] = [] // 计算路径时关着的海峡
    var needsReroute = false
    var openCost: Double = 0
    var openedDay: Int = 0
    var transit: [String]? = nil      // 陆运经过的国家（不含起点和终点）
    /// 1.6：护航（navy / convoy / stealth）
    var escort: String? = nil

    /// 当前载具在路径上的位置（0 = 起点，1 = 终点）
    var position: Double { outbound ? progress : 1 - progress }
}

struct ActiveEffect: Codable, Identifiable, Hashable {
    var id: Int
    var kind: String          // chokepoint / countryDemand / tariffWar / demand / fta / storm / smugglePause / seizureBoost
    var endsDay: Double
    var target: String?       // 海峡、国家或地区
    var targets: [String] = []
    var value: Double
    var title: String
}

struct NewsItem: Codable, Identifiable, Hashable {
    enum Tone: String, Codable { case good, bad, info, warn }
    var id: Int
    var day: Int
    var text: String
    var tone: Tone
    var concept: String? = nil
}

struct Bubble: Codable, Identifiable, Hashable {
    var id: Int
    var country: String
    var point: GeoPoint
    var expires: Double
    var reward: Int
}

struct PendingEvent: Codable, Hashable {
    var eventID: String
    var title: String
    var text: String
    var concept: String?
    var choices: [ChoiceDef]
    var country: String?
    var region: String?
    var cost: Double
    var symbol: String? = nil
    /// 当地政府施压的事件（卡片上显示「当地政府」）
    var government: Bool? = nil
}

enum GameOutcome: String, Codable {
    case playing, won, lostEnforcement, lostBankrupt, lostHQ, lostCaptured, rivalWon

    var isOver: Bool { self != .playing }
    var title: String {
        switch self {
        case .playing: return LS("进行中")
        case .won: return LS("生意做成了")
        case .lostEnforcement: return LS("全球联合执法收网")
        case .lostBankrupt: return LS("资金链断了")
        case .lostHQ: return LS("总部被查封")
        case .lostCaptured: return LS("灯塔被捕")
        case .rivalWon: return LS("对手集团称霸")
        }
    }
}

struct GameState: Codable {
    static let currentVersion = 14

    var version = GameState.currentVersion
    var seed: UInt64
    var rng: SeededRNG
    var difficultyID: String
    var weekly: String?               // 每周挑战的周编号，比如 2026-W51
    var hq: String
    var day: Double = 0
    var lastSettledDay = 0
    var cash: Double
    var influence: Double
    var enforcement: Double = 0
    var maxEnforcement: Double = 0
    var econ: [CountryEcon]
    var countries: [CountryState]
    var routes: [RouteState] = []
    var nextID = 1
    var upgrades: Set<String> = []
    var unlockedGoods: Set<String>
    var effects: [ActiveEffect] = []
    var news: [NewsItem] = []
    var bubbles: [Bubble] = []
    var pending: PendingEvent? = nil
    var outcome: GameOutcome = .playing
    var negativeCashDays = 0
    var backupUsed = false
    var totalRevenue: Double = 0
    var totalSeizures = 0
    var passiveAdjust: Double = 0
    var endDay: Int? = nil
    var stars = 0
    var seenTutorial = false
    var agent: AgentState
    var safehouses: [Safehouse] = []
    /// 无限模式：没有胜利目标，压力越来越大
    var endless: Bool? = nil
    /// 普通模式赢了以后选择接着玩
    var continuedAfterWin: Bool? = nil
    var wonDay: Int? = nil
    var governmentEvents: Int? = nil
    /// 这局开过作弊（不进排行榜）
    var cheated: Bool? = nil
    /// 作弊：灯塔不会被捕
    var invincible: Bool? = nil

    // 1.5
    /// 正在进行的街头追击（追击时时间停住）
    var chase: ChaseState? = nil
    /// 代理人和招募名单
    var operatives: [Operative]? = nil
    var recruits: [Operative]? = nil
    var recruitsDay: Int? = nil
    /// 城市设施：货仓、掩护公司、码头仓位、车队站
    var facilities: [Facility]? = nil
    /// 股市
    var market: MarketState? = nil
    /// 商战里的 AI 对手集团
    var rivals: [RivalGroup]? = nil
    /// AI 对战旁观模式：你的集团也由 AI 来经营
    var spectator: Bool? = nil
    var winnerName: String? = nil

    // 1.6
    /// 分层关税之外的一切：腐败、战区、地方势力、政府合作、通缉、外星贸易、成就
    var expansion: ExpansionState? = nil

    // 1.7
    /// AI 旁观时玩家手里的干预点
    var meddle: MeddleState? = nil

    // 1.8
    /// 升级的等级（买下来是 1 级）和每条升级树的专精等级
    var upgradeLevels: [String: Int]? = nil
    var mastery: [String: Int]? = nil
    /// 平行世界的教团：好感、圣所、诉求
    var faith: FaithWorld? = nil

    // 1.9
    /// 建国：你的国家、AI 商会的国家、正在筹备的建国
    var nations: NationWorld? = nil
    /// AI 强度：旁观时暗流 AI 的档位、动态平衡、现在谁领先、玩家有没有调低过对手
    var pilotLevel: Int? = nil
    var rubberBand: Bool? = nil
    var lastLeader: String? = nil
    var pilotTrend: Double? = nil
    var pilotTrendFrom: Double? = nil
    var aiLowered: Bool? = nil
    var rubber: [String: Double]? = nil
    var autoManage: AutoManage? = nil

    // 1.11
    /// 货物流动：每批货的去向、库存、市场饱和、海关排队、航线流量
    var flow: FlowState? = nil

    // 1.12
    /// 基地和头目，还有 AI 商会的基地
    var baseWorld: BaseState? = nil

    // 1.14
    /// 太空篇：发射场、星城前哨、在天上的货船、轨道海关的热度、外星商船
    var space: SpaceState? = nil

    // 1.15
    /// 多重宇宙篇：三个时代世界里的锚点、在路上的货、悖论值、时序署的热度、留下的回响
    var rift: RiftState? = nil

    // 1.19
    /// 离线收益：离开游戏的时间（只在 AI 代管开着时记），最近 30 天每天的身家
    var leftAt: Double? = nil
    var worthMarks: [Double]? = nil

    var dayInt: Int { Int(day) }
    /// 时间要停下来等玩家（事件卡片或街头追击）
    var blocked: Bool { pending != nil || chase != nil }
    var isSpectator: Bool { spectator == true }
    var isEndless: Bool { endless == true || continuedAfterWin == true }
}

/// 存档文件
struct GameSave: Codable {
    var version: Int
    var savedAt: Date
    var state: GameState

    static func migrate(_ data: Data) -> GameState? {
        guard let save = try? JSONDecoder().decode(GameSave.self, from: data) else { return nil }
        var s = save.state
        // 以后升级存档结构时，在这里按 save.version 逐级迁移
        // 1.17：AI 代管多了「太空篇和多重宇宙篇」，旧存档里开着代管的，默认也交给 AI
        if save.version < 13, var a = s.autoManage, !a.scope.contains("chapters") { a.scope.append("chapters"); s.autoManage = a }
        if save.version < GameState.currentVersion { s.version = GameState.currentVersion }
        return s
    }
}

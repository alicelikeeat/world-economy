import Foundation

// MARK: - 1.5 新玩法的配置：城市安全屋、街头追击、代理人、股市、商战
// 数值都在 game_config.json 的 chase / operatives / market / rivals 里。

struct ChaseExitDef: Codable, Hashable, Identifiable {
    let id: String            // metro / port / airport / safehouse / highway
    let name: String
    let symbol: String
    let risk: Double          // 基础被抓概率
    let text: String
}

struct ChaseDef: Codable, Hashable {
    let seconds: Double               // 选路线的倒计时
    let exits: [ChaseExitDef]
    let perPolice: Double             // 当地警察每一级加多少风险
    let perHunt: Double               // 追捕每一级加多少风险
    let exposureMax: Double           // 身份暴露最多加多少风险
    let allyCut: Double               // 每个盟友减多少
    let reputationCutAt100: Double
    let repeatPenalty: Double         // 每一次被追击过，下一次多一点风险
    let repeatPenaltyMax: Double
    let blockBase: Double             // 主路被设卡的基础概率
    let blockPerPolice: Double
    let blockMax: Double
    let detourRisk: Double            // 绕小路多出来的风险
    let detourBlock: Double
    let blockedRisk: Double           // 硬闯路障多出来的风险
    let hideRisk: Double              // 不选路线、原地躲藏
    let raidCashLoss: Double          // 突袭时没逃掉（还没到军队级别）的资金损失
    let escapeRadiusKm: Double        // 逃掉以后包围圈撑开多少
    let perCity: Int                  // 每座城市最多几间安全屋
    let perCountry: Int               // 每个国家最多几间
    let sameCountryMoveShare: Double  // 同一个国家里换安全屋，花费是跨国的多少
    let sameCountryCooldown: Double
}

struct SpecialtyDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String          // 待命时的被动效果说明
    // 1.8：层级。1 是街面上的人，2 市里的官员，3 省长、科技大亨、CEO，4 部长，5 总统
    var tier: Int? = nil
    var title: String? = nil          // 身份，比如「市政官员」
    var minPenetration: Double? = nil // 你在当地渗透到多少才找得到这种人
    var minReputation: Double? = nil
    var hireMult: Double? = nil
    var salaryMult: Double? = nil
    var ambition: Double? = nil       // 野心的基础值
    var movable: Bool? = nil          // 能不能换岗到别的国家

    var level: Int { tier ?? 1 }
    var canMove: Bool { movable ?? (level == 1) }
}

struct MissionDef: Codable, Hashable, Identifiable {
    let id: String            // branch / launder / intel / sabotage
    let name: String
    let symbol: String
    let text: String
    let days: Int
    let cost: Double
    let specialty: String     // 最擅长这件事的专长
    let baseChance: Double
    // 1.8：只有某种人能办的事
    var only: [String]? = nil
}

struct OperativesDef: Codable, Hashable {
    let maxCount: Int
    let recruitCount: Int
    let refreshDays: Int
    let hireBase: Double
    let hireSkill: Double
    let salaryBase: Double
    let salarySkill: Double
    let loyaltyDecay: Double
    let loyaltyPerHunt: Double
    let betrayBelow: Double
    let raiseCost: Double     // 加薪：一次性花费 = 月薪的倍数
    let codenames: [String]
    let specialties: [SpecialtyDef]
    let missions: [MissionDef]
    // 1.8
    var highTierRecruits: Int? = nil
    var bonusDays: Int? = nil       // 分红：一次 = 多少天的工资
    var bonusCooldown: Int? = nil
    var watchDays: Int? = nil
    var watchCost: Double? = nil
    var reassignCost: Double? = nil

    func specialty(_ id: String) -> SpecialtyDef { specialties.first { $0.id == id } ?? specialties[0] }
    func mission(_ id: String) -> MissionDef { missions.first { $0.id == id } ?? missions[0] }
}

struct MarketDef: Codable, Hashable {
    let listCount: Int        // 上市的国家指数数量（按 GDP 排）
    let fee: Double           // 买卖手续费
    let shortFeePerDay: Double
    let launderFee: Double    // 通过股市洗钱的损耗
    let launderFinanceFee: Double
    let launderCut: Double    // 每洗 1 百万美元，执法压力降多少
    let launderMaxCut: Double
    let launderCooldown: Int
    let crackdownDrop: Double // 严查时指数下跌
    let smugglingDrag: Double // 走私冲击当地产业
    let historyDays: Int
}

struct RivalNameDef: Codable, Hashable {
    let name: String
    let short: String
    let personality: String   // aggressive / cautious / expansion
}

struct RivalsDef: Codable, Hashable {
    let count: [String: Int]  // 难度 → 对手数量
    let groups: [RivalNameDef]
    let startCash: Double
    let startPresence: Double
    let incomePerTrillion: Double
    let costPerCountry: Double
    let expandChance: Double
    let actionChance: Double
    let competition: Double   // 同一个国家里，对手份额对你收入的压制
    let priceWarDays: Int
    let priceWarCut: Double
    let reportAlert: Double
    let reportEnforcement: Double
    let heatPerPresence: Double
    let heatDecay: Double
    let counterCost: Double
    let reportInfluence: Double
    let allyShare: Double     // 结盟花费 = 估值的多少
    let allyDays: Int
    let acquirePremium: Double
    let acquireKeep: Double   // 收购后对方份额有多少变成你的渗透
    var growth: Double? = nil         // 份额每天的自然增长率
    var entryPresence: Double? = nil  // 进入新国家时的起步份额
    var entryCost: Double? = nil
    var spectatorBoost: Double? = nil // 旁观模式里对手跑得更快
    var winNetWorthShare: Double? = nil // 对手称霸要达到你胜利资产目标的几成
    var winCountryShare: Double? = nil // 对手称霸要占的国家数是你胜利目标的几倍
    var acquireFloor: Double? = nil
}

struct FacilityDef: Codable, Hashable, Identifiable {
    let id: String            // warehouse / front / dock / depot
    let name: String
    let symbol: String
    let cost: Double
    let upkeep: Double
    var needsPort: Bool? = nil
    let text: String
    let effects: [String: Double]
}

/// 解码时缺少的字段一律报错，所以新的部分都放在一个可选的大块里
struct BusinessConfig: Codable, Hashable {
    let chase: ChaseDef
    let operatives: OperativesDef
    var faiths: [FaithDef]? = nil
    let market: MarketDef
    let rivals: RivalsDef
    let facilities: [FacilityDef]

    func facility(_ id: String) -> FacilityDef? { facilities.first { $0.id == id } }

    func exit(_ kind: String) -> ChaseExitDef { chase.exits.first { $0.id == kind } ?? chase.exits[0] }
}

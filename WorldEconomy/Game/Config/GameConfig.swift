import Foundation

// MARK: - 《暗流》配置表
// 商品、载具、升级、事件、难度和平衡参数都放在 game_config.json 里，
// 以后加新商品、新事件、新升级只需要改表，不用动引擎代码。

struct GoodDef: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let category: String      // consumer / highTariff / controlled
    let value: Double         // 每单位货物的基础价值（百万美元）
    let tariffMult: Double    // 关税倍数（奢侈品关税更高）
    let risk: Double          // 走私风险倍数
    let richBias: Double      // 越富的国家越爱买（正数）还是越不爱买（负数）
    let spread: Double        // 对渗透扩散的影响
    let startUnlocked: Bool
    var hidden: Bool? = nil   // 预留给以后版本的商品
    let blurb: String

    var isControlled: Bool { category == "controlled" || category == "contraband" }
    /// 违禁品：只能走私，碰了就会被全球通缉
    var isContraband: Bool { category == "contraband" }
    var categoryName: String {
        switch category {
        case "consumer": return LS("日用消费品")
        case "highTariff": return LS("高关税商品")
        case "controlled": return LS("管制商品")
        case "contraband": return LS("违禁品")
        default: return category
        }
    }
}

enum TransportMode: String, Codable, Hashable, CaseIterable {
    case sea, air, land
    var name: String {
        switch self {
        case .sea: return LS("海运")
        case .air: return LS("空运")
        case .land: return LS("陆运")
        }
    }
    /// 载具图标（SF Symbols）
    var symbol: String {
        switch self {
        case .sea: return "ferry.fill"
        case .air: return "airplane"
        case .land: return "truck.box.fill"
        }
    }
}

struct VehicleDef: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let mode: TransportMode
    let symbol: String
    let speedKmPerDay: Double
    let capacity: Double
    let openCost: Double
    let tripCost: Double
    let tripCostPer1000Km: Double
}

struct UpgradeDef: Codable, Identifiable, Hashable {
    let id: String
    let tree: String          // logistics / network / stealth
    let name: String
    let symbol: String
    let cost: Int
    let requires: [String]
    let excludes: [String]
    let effects: [String: Double]
    let text: String
    var unlocks: String? = nil
    /// 1.8：最多升到几级（买下来是 1 级）
    var maxLevel: Int? = nil

    static func treeName(_ tree: String) -> String {
        switch tree {
        case "logistics": return LS("物流")
        case "network": return LS("渠道")
        case "stealth": return LS("隐蔽与合规")
        default: return tree
        }
    }
}

struct EffectDef: Codable, Hashable {
    let type: String
    var value: Double? = nil
    var days: Int? = nil
    var chance: Double? = nil
    var scaleCost: Bool? = nil
    var scaleNetWorth: Double? = nil
    var amount: Double { value ?? 0 }
}

struct ChoiceDef: Codable, Hashable {
    let label: String
    let effects: [EffectDef]
    /// 需要的条件：safehouseHere / otherSafehouse / agentHere / ally / notBurned / fakeDeathReady /
    /// identity:<身份> / reputation:<数值> / influence:<数值> / branch
    var requires: [String]? = nil
    /// 选项下面的一行说明：选了会怎样
    var hint: String? = nil
    /// 选项的图标
    var symbol: String? = nil
}

struct EventDef: Codable, Identifiable, Hashable {
    let id: String
    let kind: String          // chokepoint / fxCrash / tradeWar / demand / fta / storm / choice
    let weight: Double
    let minDay: Int
    let days: Int
    var target: String? = nil
    var value: Double? = nil
    var needsAlert: Double? = nil
    var needsHunt: Int? = nil
    /// 当地政府施压：落在灯塔所在的国家
    var atAgent: Bool? = nil
    var symbol: String? = nil
    let title: String
    let text: String
    let concept: String?
    var choices: [ChoiceDef]? = nil
}

struct DifficultyDef: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let startCash: Double
    let targetNetWorth: Double
    let targetCountries: Int
    let enforcementScale: Double
    let seizureScale: Double
    let eventScale: Double
    /// 1.6：要先拿到某类成就才能选（比如传说成就解锁噩梦难度）
    var unlock: String? = nil
}

struct BalanceDef: Codable, Hashable {
    let startInfluence: Double
    let baseSpread: Double
    let deliverySeed: Double
    let passivePerTrillion: Double
    let alertDecay: Double
    let enforcementGain: Double
    let enforcementDecay: Double
    let seizureEnforcement: Double
    let landSpill: Double
    let airSeed: Double
    let branchThreshold: Double
    let eventChancePerDay: Double
    let bubbleChancePerDay: Double
    /// 外国公司渗透越深，本地政府越警觉（合规贸易也算）
    var legalAlert: Double? = nil
    /// 走私让警觉上升的速度
    var smuggleAlert: Double? = nil
    /// 当地政府施压：每天的基础概率
    var governmentChancePerDay: Double? = nil
    var governmentMinDay: Int? = nil
    var oversightGain: Double? = nil
    var oversightDecay: Double? = nil
    let licenseCost: Double
}

// MARK: - 主角「灯塔」相关配置

struct ProtagonistDef: Codable, Hashable {
    let codename: String
    let title: String
    let bio: String
    let symbol: String
}

struct SafehouseDef: Codable, Hashable {
    let baseCost: Double          // 第一间安全屋的价格（百万美元）
    let costGrowth: Double        // 每多一间贵多少
    let upkeepPerDay: Double      // 每间每天维护费
    let alertPerDay: Double       // 每间每天给所在国增加的警觉
    let minPenetration: Double    // 渗透率到多少才能开
    let seizureCut: Double        // 所在国查扣率降低
    let neighborCut: Double       // 邻国查扣率降低
    let maxCount: Int
    let moveCost: Double          // 转移到另一间安全屋的花费
    let moveCooldownDays: Double
    let moveEnforcement: Double   // 转移会让执法压力涨一点
}

struct HuntLevelDef: Codable, Hashable, Identifiable {
    let level: Int
    let name: String
    let agency: String
    let symbol: String
    let enforcement: Double       // 全球执法压力达到多少进入这一级
    let shrinkKmPerDay: Double    // 包围圈每天收紧多少公里
    var id: Int { level }
}

struct HuntDef: Codable, Hashable {
    let levels: [HuntLevelDef]
    let startRadiusKm: Double
    let maxRadiusKm: Double
    let moveBonusKm: Double
    let identityBonusKm: Double
    let allyTipKm: Double
    let allySlowdown: Double
}

struct FakeDeathDef: Codable, Hashable {
    let minLevel: Int
    let cooldownDays: Double
    let cashLoss: Double
    let enforcementKeep: Double
    let regionAlertCut: Double
    let scenes: [String]
}

struct IdentityDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String
    let effects: [String: Double]
    let switchCost: Double
}

struct IdentityRulesDef: Codable, Hashable {
    let exposurePerSeizure: Double
    let exposurePerDayPerHunt: Double
    let burnDays: Double
    let burnRadiusCut: Double
}

struct HeroDef: Codable, Hashable {
    let actCost: Double           // 善举花费占净资产的比例
    let minActCost: Double
    let repPerAct: Double
    let alertCut: Double
    let allyReputation: Double    // 声望到多少，受助国会变成暗中的盟友
    let repDecayPerDay: Double
    let seizureCutAt100: Double
    let tipChancePerDayPerAlly: Double
}

struct GameConfig: Codable {
    let version: Int
    let goods: [GoodDef]
    let vehicles: [VehicleDef]
    let upgrades: [UpgradeDef]
    let events: [EventDef]
    /// 当地政府施压（加税、查身份、查账……）
    var government: [EventDef]? = nil
    let difficulties: [DifficultyDef]
    let balance: BalanceDef
    let protagonist: ProtagonistDef
    let safehouse: SafehouseDef
    let hunt: HuntDef
    let fakeDeath: FakeDeathDef
    let identities: [IdentityDef]
    let identityRules: IdentityRulesDef
    let hero: HeroDef
    /// 1.5：城市安全屋、街头追击、代理人、股市、商战
    let business: BusinessConfig
    /// 1.6：分层关税、腐败、护航、战区、地方势力、政府合作、违禁品、外星贸易、成就
    let expansion: ExpansionConfig
    /// 1.9：建国、军队、外交、AI 商会建国
    var nation: NationDef? = nil
    /// 1.9：AI 强度五档
    var aiLevels: AILevelsDef? = nil
    /// 1.10：城市的条件和特色
    var cities: CitiesDef? = nil
    /// 1.11：货物流动、库存、海关排队
    var flow: FlowDef? = nil
    /// 1.12：基地和头目
    var bases: BasesDef? = nil
    /// 1.14：太空篇
    var space: SpaceDef? = nil
    /// 1.15：多重宇宙篇
    var rift: RiftDef? = nil

    func identity(_ id: String) -> IdentityDef { identities.first { $0.id == id } ?? identities[0] }
    func huntLevel(_ level: Int) -> HuntLevelDef {
        hunt.levels.first { $0.level == level } ?? hunt.levels[0]
    }

    var playableGoods: [GoodDef] { goods.filter { $0.hidden != true } }
    func good(_ id: String) -> GoodDef? { goods.first { $0.id == id } }
    func vehicle(_ mode: TransportMode) -> VehicleDef { vehicles.first { $0.mode == mode } ?? vehicles[0] }
    func upgrade(_ id: String) -> UpgradeDef? { upgrades.first { $0.id == id } }
    func difficulty(_ id: String) -> DifficultyDef { difficulties.first { $0.id == id } ?? difficulties[0] }

    static let shared: GameConfig = {
        guard let url = gameResourceURL("game_config", "json"),
              let data = try? Data(contentsOf: url),
              let cfg = try? JSONDecoder().decode(GameConfig.self, from: data) else {
            fatalError(LS("game_config.json 缺失或格式错误"))
        }
        return cfg
    }()
}

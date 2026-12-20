import Foundation

// MARK: - 1.14 太空篇的配置
// 星球、星城、太空资源、发射场等级、外星商船，全部写在 game_config.json 的 "space" 里。

/// 一颗星球（或者小行星带）
struct SpaceBodyDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let blurb: String
    /// 单程要几天（普通轨道）
    let travelDays: Int
    /// 每个货舱的燃料单价（百万美元）
    let fuelPerPod: Double
    /// 地球货在这里卖的倍数
    let markup: Double
    /// 发射窗口：每隔几天开一次、开几天；没有就是随时能飞
    var windowEvery: Int? = nil
    var windowDays: Int? = nil
    /// 能不能走引力弹弓（省燃料、慢）
    var slingshot: Bool? = nil
    /// 颜色（太阳系图和 3D 星球的底色），RGB 0…1
    let color: [Double]
    /// 太阳系图上离太阳多远（只是示意，不按比例）
    let orbit: Double
    /// 绕太阳一圈要几天（示意）
    let period: Double
    /// 3D 星球贴图的文件名（打包时下载的公有领域 NASA / USGS 贴图，没有就用程序生成的）
    var texture: String? = nil
}

/// 一座星城
struct ColonyDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let body: String
    let blurb: String
    /// 星城在星球上的位置（3D 星球上画标记用）
    let lat: Double
    let lon: Double
    /// 这里产的太空资源
    let resource: String
    /// 想要的地球货，和额外倍数
    let demand: [String: Double]
    /// 1.16：想要的太空资源（星城之间直达的航线），和额外倍数
    var wants: [String: Double]? = nil
    /// 殖民管理局的税、轨道海关有多严、太空巡逻舰有多强（0…1）
    let tax: Double
    let customs: Double
    let patrol: Double
    /// 建前哨要多少钱
    let outpostCost: Double
    /// 殖民管理局的名字
    let authority: String
}

/// 太空资源（从星城运回地球卖）
struct SpaceResourceDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let blurb: String
    /// 每个货舱在地球卖多少钱
    let price: Double
}

/// 发射场的一个等级
struct LaunchPadDef: Codable, Hashable {
    let cost: Double
    /// 一次能装几个货舱
    let pods: Int
    /// 同时能有几班在天上
    let flights: Int
    /// 燃料打几折
    let fuelDiscount: Double
    /// 轨道防卫站：被查的概率少几成
    let defense: Double
}

/// 外星商船带来的东西
struct SpaceBoonDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let text: String
    let cost: Double
    /// fuel：燃料打折；pods：每班多装；stealth：被查少；yield：前哨多产
    let kind: String
    let value: Double
}

/// 1.17 日冕族：住在太阳磁场环里的等离子体生命（虚构）
struct CoronaDef: Codable, Hashable {
    /// 近日轨道站：水星那座星城的前哨要几级、要花多少钱
    let stationLevel: Int
    let stationCost: Double
    let stationColony: String
    /// 换回来的晶体是哪种太空资源
    let crystal: String
    /// 交换秩序数据：每多一条航线、每多一级前哨或一间安全屋换几块；市场记录隔多少天换一次、换几块；站里最多存几块
    let perRoute: Double
    let perLevel: Double
    let marketCrystals: Double
    let marketEvery: Int
    let maxStock: Double
    /// 共鸣度：每块晶体涨多少；多少天不交换就开始降、每天降多少
    let resonancePerCrystal: Double
    let idleDays: Int
    let idleDecay: Double
    /// 太阳风暴：平均隔多少天、浮动多少天、在天上的货船晚到几天、持续几天、期间轨道海关的查缉乘几
    let stormEvery: Int
    let stormJitter: Int
    let stormDelay: Int
    let stormDays: Int
    let stormCustoms: Double
    /// 共鸣度到多少会提前几天预警；低于多少时风暴会毁掉一班货船
    let warnResonance: Double
    let warnDays: Int
    let lossResonance: Double
    /// 科研机构想抓日冕族：共鸣度到多少时出现、帮它能拿多少钱
    let researchResonance: Double
    let researchCash: Double
    /// 深层的声音：共鸣度到多少、交换过几次，送你几块晶体
    let deepResonance: Double
    let deepExchanges: Int
    let deepCrystals: Double
}

/// 1.16 星球上的国家
struct SpaceStatesDef: Codable, Hashable {
    /// 在一颗星球上建国：那里要有几级的前哨、要花多少钱和影响力
    let foundLevel: Int
    let foundCost: [String: Double]
    let foundInfluence: Double
    /// 每颗星球可选的国名（虚构）；第一个给玩家，第二个给 AI 商会
    let names: [String: [String]]
    /// 你的国家：那颗星球上的税少收几成、被拦的机会乘几、前哨多产几成、每座前哨每级每天给国库多少
    let myTaxCut: Double
    let myCustoms: Double
    let myOutput: Double
    let myIncome: Double
    /// AI 商会的国家：税乘几、被拦的机会乘几；签了贸易协定以后分别乘几
    let aiTax: Double
    let aiCustoms: Double
    let treatyTax: Double
    let treatyCustoms: Double
    /// 贸易协定要花的钱和影响力
    let treatyCost: Double
    let treatyInfluence: Double
    /// AI 商会第一次建国最早在第几天、之后隔多少天再看一次、最多建几个
    let aiFirstDay: Int
    let aiEvery: Int
    let aiMax: Int
    /// 星城之间直达的航线：燃料打几折、路上的天数按两颗星球单程天数的几成算
    let interFuel: Double
    let interDays: Double
    /// 1.19：星球国家的账（预算、太空港、星际债券、破产清算）
    var econ: PlanetEconDef? = nil
}

/// 1.19：星球上的国家也按公司经营
struct PlanetEconDef: Codable, Hashable {
    /// 每座星城每天的关税、每级太空港让关税多几成、地球补给船到港时国库抽几成
    let tariffPerColony: Double
    let portTariff: Double
    let supplyCut: Double
    /// 预算：基数、每座前哨多几成；紧 / 正常 / 宽 三档的倍数；轨道站、补给、安保各占几成
    let budgetBase: Double
    let budgetPerOutpost: Double
    let levels: [Double]
    let split: [String: Double]
    /// 太空港：每级的造价、每级每天的收入和维护
    let portCosts: [Double]
    let portIncome: Double
    let portUpkeep: Double
    /// 分红：国库留多少，其余每 30 天转回集团
    let dividendReserve: Double
    /// 每 30 天有几成机会出意外（补给船事故、太阳风暴修站），花多少
    let shockChance: Double
    let shockMin: Double
    let shockMax: Double
    /// 星际债券的面额、期限
    let bondAmounts: [Double]
    let bondTerms: [Int]
    /// 违约后的重组期、清算后多少天才能在同一颗星球再建国
    let distressDays: Int
    let refoundCooldown: Int
    /// AI 商会的国家：每座星城每天的收入
    let aiIncomePerColony: Double
}

struct SpaceDef: Codable, Hashable {
    let bodies: [SpaceBodyDef]
    let colonies: [ColonyDef]
    let resources: [SpaceResourceDef]
    let pads: [LaunchPadDef]
    let boons: [SpaceBoonDef]
    /// 每个地球货舱值多少（货物 value × 这个数）
    let podValue: Double
    /// 在地球进货花多少（货值的几成）
    let buyShare: Double
    /// 护航一班多少钱（按单程天数）
    let escortPerDay: Double
    /// 前哨：每级每天产多少货舱、每级能存多少、每级每天的小收入、升级花费倍数
    let outputPerLevel: Double
    let stockPerLevel: Double
    let incomePerLevel: Double
    let upgradeMult: Double
    let maxOutpostLevel: Int
    /// 走私被查的基础概率、热度每天降多少、到多少会突袭前哨
    let interceptBase: Double
    let heatDecay: Double
    let raidHeat: Double
    /// 太空篇的胜利：几个星城有前哨（按难度）、太空收入要到普通目标的几成
    let winColonies: [String: Int]
    let winRevenueShare: Double
    /// 1.14：算进胜利的前哨至少几级、要分布在几颗星球上（按难度）
    var winLevel: [String: Int]? = nil
    var winBodies: [String: Int]? = nil
    /// 往一座星城送过几批货以后才能在那里建前哨
    var outpostDeliveries: Int? = nil
    /// 开局：发射场在你总部的国家，额外给的钱和影响力；上一局的声望最多折算多少
    let startCash: Double
    let startInfluence: Double
    let prestigeMax: Double
    /// 外星商船：平均隔几天来一次、停几天、收太空资源的倍数
    let alienEvery: Int
    let alienStay: Int
    let alienBuyMult: Double
    /// 可以当发射场的国家
    let launchSites: [String: String]
    /// 1.16：星球上的国家
    var states: SpaceStatesDef? = nil
    /// 1.17：日冕族
    var corona: CoronaDef? = nil

    func body(_ id: String) -> SpaceBodyDef? { bodies.first { $0.id == id } }
    func colony(_ id: String) -> ColonyDef? { colonies.first { $0.id == id } }
    func resource(_ id: String) -> SpaceResourceDef? { resources.first { $0.id == id } }
    func boon(_ id: String) -> SpaceBoonDef? { boons.first { $0.id == id } }
    func pad(_ level: Int) -> LaunchPadDef { pads[max(0, min(pads.count - 1, level - 1))] }
}

import Foundation

// MARK: - 1.15 多重宇宙篇的配置
// 世界、港口、年代货物、回响，全部写在 game_config.json 的 "rift" 里。以后加新世界只改配置。

/// 一个时代世界里的港口（真实地名，城市名不翻译）
struct RiftPortDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let lat: Double
    let lon: Double
    /// 这个港口的海关有多严（0…1）、合法货收多少税
    let customs: Double
    let tax: Double
    /// 冷战年代：west / east / neutral；别的世界不用
    var bloc: String? = nil
    /// 2080：已经被淹的老港口，只在地图上画个影子
    var drowned: Bool? = nil
    let blurb: String
}

/// 一种年代货物
struct RiftGoodDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    /// 一箱的进价（百万美元）
    let price: Double
    /// 在哪些港口能进到原价货；别的港口贵一些
    let from: [String]
    /// 在哪个港口卖几倍
    let sell: [String: Double]
    /// 违禁品：不能报关，只能走私
    var contraband: Bool? = nil
    /// 冷战年代：卖进哪一边（east / west）的港口就算违禁品
    var embargo: String? = nil
    /// 超前货：只能从未来的锚点带去过去的世界，卖得贵，悖论值涨得快
    var future: Bool? = nil
    /// 超前货在过去的世界卖几倍
    var futureMult: Double? = nil
    let blurb: String
}

/// 回响：在过去留下的布局，会在主世界（地球这一局）变成一点好处
struct RiftEchoDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let text: String
    let cost: Double
    /// cash：一笔钱；influence：影响力；passive：被动收入多几成；enforcement：全球执法降几点；reputation：名声
    let effects: [EffectDef]
}

/// 一个时代世界
struct RiftWorldDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let year: Int
    let symbol: String
    let blurb: String
    /// 过去还是未来
    let past: Bool
    /// 地图的色调（RGB 0…1）和饱和度
    let tint: [Double]
    let saturation: Double
    /// 这个年代管走私的机构（虚构）
    let agency: String
    /// 船有多快：每天走多少公里
    let kmPerDay: Double
    /// 开第一个锚点前要付的穿越勘察费
    let crossingCost: Double
    let ports: [RiftPortDef]
    let goods: [RiftGoodDef]
    var echoes: [RiftEchoDef]? = nil
    /// 地图上画的航线（港口 id 两两相连），比如 2080 的北极航线
    var lanes: [[String]]? = nil

    func port(_ id: String) -> RiftPortDef? { ports.first { $0.id == id } }
    func good(_ id: String) -> RiftGoodDef? { goods.first { $0.id == id } }
    var livePorts: [RiftPortDef] { ports.filter { $0.drowned != true } }
}

/// 锚点安全屋的一个等级
struct RiftAnchorLevelDef: Codable, Hashable {
    let cost: Double
    /// 一趟能装几箱、这个世界同时能跑几趟、每天的小收入
    let crates: Int
    let runs: Int
    let income: Double
}

struct RiftDef: Codable, Hashable {
    let worlds: [RiftWorldDef]
    let anchorLevels: [RiftAnchorLevelDef]
    /// 不在原产港口进货要贵几成
    let offSourceMult: Double
    /// 超前货送到过去的世界：路上几天、每箱涨几点悖论值
    let futureDays: Int
    let paradoxPerCrate: Double
    /// 悖论值每天降多少、到多少时间线自我修复、修复后降到多少；留一处回响涨多少
    let paradoxDecay: Double
    let paradoxRepair: Double
    let paradoxAfterRepair: Double
    let echoParadox: Double
    /// 回响：一局最多几处、每个世界最多几处、锚点几级才能留
    let maxEchoes: Int
    let echoesPerWorld: Int
    let echoLevel: Int
    /// 走私被查的基础概率；时序署的热度：每趟涨多少、超前货多涨多少、每天降多少、到多少会突袭锚点
    let interceptBase: Double
    let chronoPerRun: Double
    let chronoFuture: Double
    let chronoDecay: Double
    let raidHeat: Double
    /// 胜利：三个世界都要有几级以上的锚点（按难度）、裂隙营收要到普通目标的几倍
    let winLevel: [String: Int]
    let winRevenueShare: Double
    /// 个别难度的营收倍数（没写就用上面那个）
    var winRevenueShareBy: [String: Double]? = nil
    /// 开局多给的钱和影响力；上一局的声望最多折算多少
    let startCash: Double
    let startInfluence: Double
    let prestigeMax: Double

    func world(_ id: String) -> RiftWorldDef? { worlds.first { $0.id == id } }
    func level(_ lv: Int) -> RiftAnchorLevelDef { anchorLevels[max(0, min(anchorLevels.count - 1, lv - 1))] }
    var maxLevel: Int { anchorLevels.count }
    /// 超前货（只在未来的世界里有）
    var futureGoods: [(RiftWorldDef, RiftGoodDef)] {
        worlds.filter { !$0.past }.flatMap { w in w.goods.filter { $0.future == true }.map { (w, $0) } }
    }
}

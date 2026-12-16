import Foundation

// MARK: - 1.11：货物流动的参数（全部在 game_config.json 的 flow 里）

struct FlowDef: Codable, Hashable {
    /// 一批货给这个国家的这种货带来多少「饱和」（再除以市场大小）
    let glutPerBatch: Double
    /// 饱和每天消退几成
    let glutDecay: Double
    /// 饱和低于这个数，到货全部卖掉
    let glutFree: Double
    /// 超过门槛后，每多一点饱和，少卖多少
    let glutSlope: Double
    /// 最少能当场卖掉几成
    let minSellShare: Double
    /// 市场大小：基础值 + 系数 × √(GDP 占全球的比重)
    let marketBase: Double
    let marketGDP: Double
    /// 落脚城市正好想要这种货：市场加多少
    let marketCityDemand: Double
    /// 在国内每多一个有建筑的城市（分销线），市场加多少
    let marketPerOutlet: Double
    /// 库存每天能卖掉的比例（市场越空卖得越快）
    let stockSellRate: Double
    /// 每天仓储费（按库存价值）：自己有货仓的国家 / 租仓库
    let feeOwnWarehouse: Double
    let feeRented: Double
    /// 有自己的货仓，保质期延长到几倍
    let warehouseShelfMult: Double
    /// 各种货的保质期（天），不在表里的不会过期
    let shelfDays: [String: Int]
    /// 可以拆解回收的货
    let scrappable: [String]
    /// 甩卖、拆解回收的比例；转运的费用比例
    let dumpShare: Double
    let scrapShare: Double
    let transferFee: Double
    /// 违禁品放在库存里，每天给当地加多少警觉
    let contrabandAlertPerDay: Double
    /// 销毁一批违禁品：当地警觉和暴露降多少
    let destroyAlert: Double
    let destroyExposure: Double
    /// 海关：一批货进港排队加多少，每天消退几成，超过多少开始堵
    let queuePerBatch: Double
    let queueDecay: Double
    let queueCapacity: Double
    /// 堵的时候：每超过 1 批，车船慢多少；走私被查的概率少多少（检查员忙不过来）
    let queueSlow: Double
    let queueSlowMax: Double
    let queueInspectCut: Double
    let queueInspectCutMax: Double
    /// 航线流量：每送达一批加 1，每天消退几成
    let volumeDecay: Double
    /// 记多少批的流水
    let batchLog: Int
}

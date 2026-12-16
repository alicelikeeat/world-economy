import Foundation

// MARK: - 1.10：城市的条件和特色
// 每座城市的大小、港口、机场、首都、警力、腐败、地下势力、房价、需求和特产都从数据里推出来；
// 少数城市有手工定的特色（自由贸易港、金融中心……），写在 game_config.json 的 cities 里。

struct CityTagDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String
    /// 在这座城市有建筑时，给所在国家加的效果（和设施效果同名：revenue / alert / seaSeizure / landSeizure / passive）
    let effects: [String: Double]
    /// 条件的修正：police / corruption / underworld / wealth / rent 加减
    var shifts: [String: Double]? = nil
    /// 这类城市特别想要的货
    var demand: [String]? = nil
    let cities: [String]
}

struct CitiesDef: Codable, Hashable {
    let tags: [CityTagDef]
    let portRadiusKm: Double
    let airportRadiusKm: Double
    /// 每个国家能落脚的大城市数量（另外加上有特色的城市）
    let topCities: Int
    /// 城市里的需求对上了货，送到这个国家的收入加几成
    let demandBonus: Double
    /// 房价对安全屋和建筑价格的影响（价格 × 房价^这个数）
    let rentCostPower: Double
    /// 楼盘：最小城市规模、收入跟城市富裕程度和规模挂钩
    let estateMinSize: Int
    /// 楼盘按造价的几成算进身价
    let estateAssetShare: Double

    func tag(_ id: String) -> CityTagDef? { tags.first { $0.id == id } }
}

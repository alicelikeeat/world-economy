import Foundation

// MARK: - 1.10：城市
// 城市的条件不进存档：每次从地名数据、国家数据和特色表里算出来，同一座城市每次都一样。

struct CityProfile: Hashable {
    let name: String
    let country: String
    let point: GeoPoint
    let populationK: Int
    let capital: Bool
    /// 1…5：小城、中等城市、大城市、特大城市、超级都市
    let size: Int
    let port: Bool
    let airport: Bool
    /// 0…1
    let wealth: Double
    let police: Double
    let corruption: Double
    let underworld: Double
    /// 房价倍数，大约 0.5…2.6
    let rent: Double
    /// 特别想要的货（货物 id）
    let demand: [String]
    /// 本地便宜的特产（货物 id）
    let supply: [String]
    /// 特色（CityTagDef 的 id）
    let tags: [String]

    var sizeName: String { [LS("小城"), LS("中等城市"), LS("大城市"), LS("特大城市"), LS("超级都市")][max(0, min(4, size - 1))] }
    var key: String { country + "|" + name }

    static func level(_ v: Double) -> String {
        v >= 0.75 ? LS("很高") : v >= 0.55 ? LS("偏高") : v >= 0.35 ? LS("中等") : v >= 0.18 ? LS("偏低") : LS("很低")
    }
    var rentName: String { rent >= 1.8 ? LS("很贵") : rent >= 1.25 ? LS("偏贵") : rent >= 0.85 ? LS("中等") : LS("便宜") }
}

/// 算好的城市条件缓存（只读数据算出来的，所有存档共用）
final class CityCache {
    static let shared = CityCache()
    private var map: [String: CityProfile] = [:]
    private let lock = NSLock()
    func get(_ key: String) -> CityProfile? { lock.lock(); defer { lock.unlock() }; return map[key] }
    func put(_ p: CityProfile) { lock.lock(); map[p.key] = p; lock.unlock() }
}

extension GameEngine {

    var citiesDef: CitiesDef? { cfg.cities }

    /// 地名按字节算的稳定随机数（0…1），同名同国每次一样
    static func cityNoise(_ s: String, _ salt: UInt64) -> Double {
        var h: UInt64 = 1469598103934665603 &+ salt &* 1099511628211
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        h ^= h >> 29; h = h &* 0xbf58476d1ce4e5b9; h ^= h >> 32
        return Double(h % 1_000_000) / 1_000_000
    }

    /// 城市的条件。找不到这座城市时，用国家中心点拼一个「某某市区」
    func city(_ name: String, in country: String) -> CityProfile? {
        let key = country + "|" + name
        if let p = CityCache.shared.get(key) { return p }
        guard let d = def(country) else { return nil }
        let place = PlacesData.shared.byCountry[country]?.first { $0.kind == .city && $0.name == name }
        let point = place?.point ?? d.labelPoint
        let pop = place?.populationK ?? 400
        let capital = place?.capital ?? true
        let p = makeCity(name: name, country: d, point: point, pop: pop, capital: capital)
        CityCache.shared.put(p)
        return p
    }

    private func makeCity(name: String, country d: CountryDef, point: GeoPoint, pop: Int, capital: Bool) -> CityProfile {
        let cd = citiesDef
        let tags = (cd?.tags ?? []).filter { $0.cities.contains(name) }
        func shift(_ k: String) -> Double { tags.reduce(0) { $0 + ($1.shifts?[k] ?? 0) } }
        let n = { (salt: UInt64) in GameEngine.cityNoise(d.id + name, salt) - 0.5 }   // -0.5…0.5

        let size = pop >= 8000 ? 5 : pop >= 3000 ? 4 : pop >= 1000 ? 3 : pop >= 300 ? 2 : 1
        let places = PlacesData.shared.byCountry[d.id] ?? []
        let portR = cd?.portRadiusKm ?? 40, airR = cd?.airportRadiusKm ?? 50
        var port = places.contains { $0.kind == .port && Geo.distanceKm($0.point, point) <= portR }
        if let cp = d.port, Geo.distanceKm(GeoPoint(lat: cp.lat, lon: cp.lon), point) <= portR * 1.5 { port = true }
        if tags.contains(where: { $0.id == "freePort" || $0.id == "megaPort" }) { port = true }
        let airport = size >= 4 || tags.contains { $0.id == "airHub" } || places.contains { $0.kind == .airport && Geo.distanceKm($0.point, point) <= airR }

        let gdppc = max(300, d.gdpPerCapita)
        var wealth = log10(gdppc / 500) / log10(100_000.0 / 500)
        wealth += (capital ? 0.05 : 0) + Double(size) * 0.02 + n(1) * 0.12 + shift("wealth")
        wealth = min(1, max(0, wealth))

        var police = d.customs * 0.5 + d.protection * 0.3 + (capital ? 0.12 : 0) + Double(size) * 0.025 + n(2) * 0.16 + shift("police")
        police = min(0.95, max(0.05, police))
        var corruption = (1 - wealth) * 0.62 + n(3) * 0.3 + (capital ? 0.04 : 0) + shift("corruption")
        corruption = min(0.95, max(0.03, corruption))
        var underworld = corruption * 0.45 + Double(size) * 0.06 + (port ? 0.08 : 0) + n(4) * 0.24 + shift("underworld")
        underworld = min(0.95, max(0.03, underworld))
        var rent = 0.55 + wealth * 1.15 + Double(size) * 0.11 + (capital ? 0.15 : 0) + n(5) * 0.2 + shift("rent")
        rent = min(2.6, max(0.5, rent))

        // 需求：每种货打个分，取前三
        var score: [String: Double] = [:]
        for g in cfg.playableGoods {
            var s = n(UInt64(10 + g.id.utf8.count)) * 0.3
            switch g.id {
            case "luxury", "wine", "art": s += wealth * 1.2 + Double(size) * 0.05
            case "electronics", "fashion": s += Double(size) * 0.18 + 0.2
            case "chips", "batteries", "rareEarth", "solar": s += wealth * 0.5 + (port ? 0.2 : 0)
            case "medicine": s += (1 - wealth) * 1.0
            case "coffee": s += wealth * 0.6 + Double(size) * 0.05
            case "gold": s += corruption * 0.5 + 0.2
            case "timber": s += wealth * 0.4
            case "contraband": s += underworld * 0.9 + corruption * 0.3 - police * 0.4
            default: break
            }
            for t in tags where t.demand?.contains(g.id) == true { s += 0.9 }
            score[g.id] = s
        }
        let demand = score.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(3).map(\.key)

        // 特产：按地区
        var supplyPool: [String]
        switch d.region {
        case "East Asia & Pacific": supplyPool = ["electronics", "batteries", "solar", "fashion"]
        case "Europe & Central Asia": supplyPool = ["wine", "luxury", "art", "medicine"]
        case "Latin America & Caribbean": supplyPool = ["coffee", "timber", "gold"]
        case "Middle East & North Africa": supplyPool = ["gold", "luxury", "fashion"]
        case "North America": supplyPool = ["chips", "art", "medicine"]
        case "South Asia": supplyPool = ["medicine", "fashion", "coffee"]
        case "Sub-Saharan Africa": supplyPool = ["gold", "coffee", "timber"]
        default: supplyPool = ["electronics", "fashion"]
        }
        if d.id == "CHN" { supplyPool.append("rareEarth") }
        supplyPool = supplyPool.filter { !demand.contains($0) }
        let start = Int(GameEngine.cityNoise(name, 7) * Double(max(1, supplyPool.count)))
        let supply = (0..<min(2, supplyPool.count)).map { supplyPool[(start + $0) % supplyPool.count] }

        return CityProfile(name: name, country: d.id, point: point, populationK: pop, capital: capital, size: size,
                           port: port, airport: airport, wealth: wealth, police: police, corruption: corruption,
                           underworld: underworld, rent: rent, demand: demand, supply: supply, tags: tags.map(\.id))
    }

    /// 可以落脚的城市：最大的几座，再加上这个国家里有特色的城市
    func landingCities(_ country: String) -> [PlaceDef] {
        let top = PlacesData.shared.topCities(country, limit: citiesDef?.topCities ?? 6)
        let tagged = Set((citiesDef?.tags ?? []).flatMap(\.cities))
        let extra = (PlacesData.shared.byCountry[country] ?? []).filter { $0.kind == .city && tagged.contains($0.name) && !top.contains($0) }
        return top + extra.prefix(3)
    }

    /// 房价对价格的影响
    func rentMult(_ city: String?, _ country: String) -> Double {
        guard let c = city, let p = self.city(c, in: country) else { return 1 }
        return pow(p.rent, citiesDef?.rentCostPower ?? 0.5)
    }

    /// 你在这个国家有建筑（安全屋或设施）的城市
    func myCities(in country: String) -> [String] {
        var out: [String] = []
        for h in state.safehouses where h.country == country { if let c = h.city, !out.contains(c) { out.append(c) } }
        for f in facilities where f.country == country && !out.contains(f.city) { out.append(f.city) }
        return out
    }

    /// 城市特色给国家加的效果：在有特色的城市里有建筑才算，每项最多 ±15%
    func cityTagEffect(_ country: String, _ key: String) -> Double {
        guard let cd = citiesDef else { return 0 }
        var sum = 0.0
        for c in myCities(in: country) {
            guard let p = city(c, in: country) else { continue }
            for t in p.tags { sum += cd.tag(t)?.effects[key] ?? 0 }
        }
        return max(-0.15, min(0.15, sum))
    }

    /// 送到这个国家的货，正好是你落脚的城市想要的：收入加成
    func cityDemandBonus(_ country: String, _ good: String) -> Double {
        guard let b = citiesDef?.demandBonus else { return 1 }
        for c in myCities(in: country) where city(c, in: country)?.demand.contains(good) == true { return 1 + b }
        return 1
    }

    /// 城市里每样建筑（地图和城市标签上用）
    func buildings(inCity c: String, country: String) -> [(symbol: String, name: String)] {
        var out: [(String, String)] = []
        let n = houses(inCity: c, country: country).filter { base(house: $0.id) == nil }.count
        if n > 0 { out.append(("house.fill", n > 1 ? LS("安全屋 ×{0}", n) : LS("安全屋"))) }
        for b in bases where b.country == country && b.city == c { out.append(("house.lodge.fill", LS("基地 {0} 级", b.level))) }
        for rb in rivalBases where rb.country == country && rb.city == c { out.append(("shield.lefthalf.filled", LS("{0}的基地", rival(rb.rival)?.short ?? LS("对手")))) }
        for f in facilities where f.country == country && f.city == c {
            if let d = cfg.business.facility(f.kind) { out.append((d.symbol, d.name)) }
        }
        return out
    }

    /// 楼盘的收入倍数：城市越富越大，收得越多
    func estateIncomeMult(_ c: String, _ country: String) -> Double {
        guard let p = city(c, in: country) else { return 1 }
        return 0.5 + p.wealth * 0.9 + Double(p.size) * 0.12
    }

    /// 楼盘算进身价的部分
    var estateAssets: Double {
        let share = citiesDef?.estateAssetShare ?? 0
        guard share > 0 else { return 0 }
        let base = cfg.business.facility("estate")?.cost ?? 0
        return facilities.filter { $0.kind == "estate" }.reduce(0) { $0 + base * rentMult($1.city, $1.country) * share }
    }
}

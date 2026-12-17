import Foundation
#if canImport(simd)
import simd
#endif

// MARK: - 世界数据：国家、港口、航道网格、国家编号地图
// 由 scripts/game/build_world.py 用 Natural Earth 数据生成；
// 32 个 app 里有真实数据的国家，开局时用世界银行数据覆盖人口、人均 GDP 和贸易占比。

struct GeoPoint: Codable, Hashable {
    var lat: Double
    var lon: Double
}

struct PortDef: Codable, Hashable {
    let name: String
    let lat: Double
    let lon: Double
    var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

struct CountryDef: Codable, Identifiable, Hashable {
    let id: String
    let index: Int
    let name: String
    let nameEn: String
    let region: String
    let income: Int
    let label: [Double]
    var population: Double
    var gdpPerCapita: Double
    var tariff: Double
    var tradeShare: Double
    let customs: Double
    let protection: Double
    let airHub: Int
    let port: PortDef?
    let airport: GeoPoint
    let neighbors: [String]

    var gdp: Double { population * gdpPerCapita }
    var labelPoint: GeoPoint { GeoPoint(lat: label[0], lon: label[1]) }
    var hasPort: Bool { port != nil }

    var regionName: String {
        switch region {
        case "East Asia & Pacific": return LS("东亚和太平洋")
        case "Europe & Central Asia": return LS("欧洲和中亚")
        case "Latin America & Caribbean": return LS("拉美和加勒比")
        case "Middle East & North Africa": return LS("中东和北非")
        case "North America": return LS("北美")
        case "South Asia": return LS("南亚")
        case "Sub-Saharan Africa": return LS("撒哈拉以南非洲")
        default: return region
        }
    }
}

struct ChokepointDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let cells: [[Int]]
}

private struct CountriesFile: Codable {
    let version: Int
    let countries: [CountryDef]
}

private struct SeaLanesFile: Codable {
    let width: Int
    let height: Int
    let chokepoints: [ChokepointDef]
    let portCells: [String: [Int]]
}

final class WorldData {
    let countries: [CountryDef]
    let byID: [String: Int]          // 国家代码 → 数组下标
    let byIndex: [Int: Int]          // 地图编号 → 数组下标
    let gridWidth: Int
    let gridHeight: Int
    let seaGrid: [UInt8]             // 1 = 陆地 / 冰
    let chokepoints: [ChokepointDef]
    let portCells: [String: (Int, Int)]
    let idMap: [UInt8]               // 2048×1024，像素值 = 国家编号
    let idMapWidth = 2048
    let idMapHeight = 1024
    let totalGDP: Double

    init(countries: [CountryDef], lanes: SeaLanesFileData, idMap: [UInt8]) {
        self.countries = countries
        var a: [String: Int] = [:], b: [Int: Int] = [:]
        for (i, c) in countries.enumerated() { a[c.id] = i; b[c.index] = i }
        byID = a; byIndex = b
        gridWidth = lanes.width; gridHeight = lanes.height
        seaGrid = lanes.grid
        chokepoints = lanes.chokepoints
        portCells = lanes.portCells
        self.idMap = idMap
        totalGDP = countries.reduce(0) { $0 + $1.gdp }
    }

    func country(_ id: String) -> CountryDef? { byID[id].map { countries[$0] } }

    /// 经纬度 → 国家（海上返回 nil）
    func countryAt(_ p: GeoPoint) -> CountryDef? {
        let x = min(idMapWidth - 1, max(0, Int((p.lon + 180) / 360 * Double(idMapWidth))))
        let y = min(idMapHeight - 1, max(0, Int((90 - p.lat) / 180 * Double(idMapHeight))))
        let v = Int(idMap[y * idMapWidth + x])
        guard v > 0, v < 255, let i = byIndex[v] else { return nil }
        return countries[i]
    }

    // MARK: 加载

    static let shared: WorldData = load()

    struct SeaLanesFileData {
        let width: Int
        let height: Int
        let grid: [UInt8]
        let chokepoints: [ChokepointDef]
        let portCells: [String: (Int, Int)]
    }

    private static func resource(_ name: String, _ ext: String) -> Data {
        guard let url = gameResourceURL(name, ext),
              let d = try? Data(contentsOf: url) else { fatalError(LS("缺少游戏资源 {0}.{1}", name, ext)) }
        return d
    }

    private static func load() -> WorldData {
        let dec = JSONDecoder()
        guard let cf = try? dec.decode(CountriesFile.self, from: resource("world_countries", "json")),
              let lf = try? dec.decode(SeaLanesFile.self, from: resource("sea_lanes", "json")) else {
            fatalError(LS("世界数据格式错误"))
        }
        let grid = [UInt8](resource("sea_grid", "bin"))
        var ports: [String: (Int, Int)] = [:]
        for (k, v) in lf.portCells where v.count == 2 { ports[k] = (v[0], v[1]) }
        let lanes = SeaLanesFileData(width: lf.width, height: lf.height, grid: grid, chokepoints: lf.chokepoints, portCells: ports)
        let ids = [UInt8](resource("globe_ids", "bin"))
        return WorldData(countries: cf.countries, lanes: lanes, idMap: ids)
    }

    /// 用 app 里的世界银行数据覆盖国家的经济数值（只覆盖有数据的国家）
    func withLiveData(_ lookup: (String) -> (population: Double?, gdpPerCapita: Double?, tradeShare: Double?)) -> [CountryDef] {
        countries.map { c in
            var c = c
            let v = lookup(c.id)
            if let p = v.population, p > 0 { c.population = p }
            if let g = v.gdpPerCapita, g > 0 { c.gdpPerCapita = g }
            if let t = v.tradeShare, t > 0 { c.tradeShare = min(200, t) }
            return c
        }
    }
}

// MARK: - 地理计算

enum Geo {
    static let earthRadiusKm = 6371.0

    static func distanceKm(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let la1 = a.lat * .pi / 180, la2 = b.lat * .pi / 180
        let dla = la2 - la1, dlo = (b.lon - a.lon) * .pi / 180
        let h = sin(dla / 2) * sin(dla / 2) + cos(la1) * cos(la2) * sin(dlo / 2) * sin(dlo / 2)
        return 2 * earthRadiusKm * asin(min(1, sqrt(h)))
    }

    /// 从 a 看 b 的方位角（弧度，正北为 0，顺时针）
    static func bearing(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let la1 = a.lat * .pi / 180, la2 = b.lat * .pi / 180, dlo = (b.lon - a.lon) * .pi / 180
        return atan2(sin(dlo) * cos(la2), cos(la1) * sin(la2) - sin(la1) * cos(la2) * cos(dlo))
    }

    static func pathLengthKm(_ pts: [GeoPoint]) -> Double {
        guard pts.count > 1 else { return 0 }
        var d = 0.0
        for i in 1..<pts.count { d += distanceKm(pts[i - 1], pts[i]) }
        return d
    }

    /// 经纬度 → 单位球上的点（经度 0 朝 +z，北极朝 +y）
    static func vector(_ p: GeoPoint, radius: Double = 1) -> SIMD3<Float> {
        let la = p.lat * .pi / 180, lo = p.lon * .pi / 180
        return SIMD3<Float>(Float(radius * cos(la) * sin(lo)), Float(radius * sin(la)), Float(radius * cos(la) * cos(lo)))
    }

    static func geo(_ v: SIMD3<Float>) -> GeoPoint {
        let n = simd_normalize(v)
        return GeoPoint(lat: Double(asin(max(-1, min(1, n.y)))) * 180 / .pi,
                        lon: Double(atan2(n.x, n.z)) * 180 / .pi)
    }

    /// 大圆航线上的插值点
    static func greatCircle(_ a: GeoPoint, _ b: GeoPoint, steps: Int) -> [GeoPoint] {
        let va = simd_normalize(vectorD(a)), vb = simd_normalize(vectorD(b))
        let dot = max(-1, min(1, simd_dot(va, vb)))
        let omega = acos(dot)
        guard omega > 1e-6 else { return [a, b] }
        return (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let v = (sin((1 - t) * omega) * va + sin(t * omega) * vb) / sin(omega)
            return GeoPoint(lat: asin(max(-1, min(1, v.y))) * 180 / .pi, lon: atan2(v.x, v.z) * 180 / .pi)
        }
    }

    private static func vectorD(_ p: GeoPoint) -> SIMD3<Double> {
        let la = p.lat * .pi / 180, lo = p.lon * .pi / 180
        return SIMD3<Double>(cos(la) * sin(lo), sin(la), cos(la) * cos(lo))
    }
}


/// 游戏资源的位置：平时在 app 包里；命令行平衡测试时用环境变量 DARKCURRENT_RESOURCES 指定目录
func gameResourceURL(_ name: String, _ ext: String) -> URL? {
    if let dir = ProcessInfo.processInfo.environment["DARKCURRENT_RESOURCES"] {
        let u = URL(fileURLWithPath: dir).appendingPathComponent("\(name).\(ext)")
        if FileManager.default.fileExists(atPath: u.path) { return u }
    }
    return Bundle.main.url(forResource: name, withExtension: ext)
}

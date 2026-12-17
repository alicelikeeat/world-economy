import SwiftUI
import MapLibre
import CoreLocation

// MARK: - 开源地图离线包（1.7）
// 地图数据来自 OpenStreetMap（ODbL），矢量瓦片和样式由 OpenFreeMap 免费提供，用 MapLibre 显示。
// OpenFreeMap 允许 app 做离线下载，条件是：每次下载由玩家亲手发起，最多 3000 块瓦片、50 MB，
// 最多 4 个并发请求，并且带能认出本 app 的 User-Agent。这里全部照做：
// 只按城市下载、先算好瓦片数再开始、超过 50 MB 立刻停下删掉、同一时间只下载一个城市。

enum OfflineMapSource {
    static let styleURL = URL(string: "https://tiles.openfreemap.org/styles/dark")!
    static let attribution = LS("© OpenFreeMap · © OpenMapTiles · 地图数据 © OpenStreetMap 贡献者")
    static let license = LS("OpenStreetMap 数据按开放数据库许可（ODbL）提供。")
    static let maxTiles = 3_000
    static let maxBytes: UInt64 = 50 * 1_024 * 1_024
    static let parallel = 4
    static let minZoom = 10.0
    static let maxZoom = 14.0      // OpenFreeMap 的矢量瓦片到 14 级，再放大由 MapLibre 自己细化

    static var userAgent: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "DarkCurrent-WorldEconomy/\(v) (build \(b); iOS; offline city packs; github.com/alicelikeeat/world-economy)"
    }

    /// 只设置一次：限制并发、带上 User-Agent
    static func configureNetwork() {
        guard !configured else { return }
        configured = true
        let cfg = URLSessionConfiguration.default
        cfg.httpMaximumConnectionsPerHost = parallel
        cfg.httpAdditionalHeaders = ["User-Agent": userAgent]
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = cfg
    }
    private static var configured = false

    // MARK: 估算

    struct Estimate {
        let tiles: Int
        let megabytes: Double
        var allowed: Bool { tiles <= OfflineMapSource.maxTiles && megabytes <= Double(OfflineMapSource.maxBytes) / 1_048_576 }
    }

    static func bounds(center: GeoPoint, radiusKm: Double) -> MLNCoordinateBounds {
        let dLat = radiusKm / 111
        let dLon = radiusKm / (111 * max(0.15, cos(center.lat * .pi / 180)))
        return MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: max(-84, center.lat - dLat), longitude: center.lon - dLon),
                                   ne: CLLocationCoordinate2D(latitude: min(84, center.lat + dLat), longitude: center.lon + dLon))
    }

    /// 按 10～14 级逐级数瓦片。每块平均按 45 KB 算，再加字体和图标约 3 MB
    static func estimate(center: GeoPoint, radiusKm: Double) -> Estimate {
        let b = bounds(center: center, radiusKm: radiusKm)
        var n = 0
        for z in Int(minZoom)...Int(maxZoom) {
            let a = tile(b.sw, z), c = tile(b.ne, z)
            n += (abs(c.x - a.x) + 1) * (abs(c.y - a.y) + 1)
        }
        // 还有一套低分辨率的地形底图（只到很低的级别）
        n += 6
        return Estimate(tiles: n, megabytes: Double(n) * 0.045 + 3)
    }

    private static func tile(_ c: CLLocationCoordinate2D, _ z: Int) -> (x: Int, y: Int) {
        let n = pow(2.0, Double(z))
        let x = Int((c.longitude + 180) / 360 * n)
        let r = c.latitude * .pi / 180
        let y = Int((1 - log(tan(r) + 1 / cos(r)) / .pi) / 2 * n)
        return (x, y)
    }
}

/// 玩家能选的范围
enum PackRadius: Double, CaseIterable, Identifiable {
    case block = 3, district = 8, city = 15
    var id: Double { rawValue }
    var name: String {
        switch self {
        case .block: return LS("街区 3 公里")
        case .district: return LS("城区 8 公里")
        case .city: return LS("全城 15 公里")
        }
    }
}

/// 存在离线包里的说明
struct PackContext: Codable {
    var city: String
    var country: String
    var lat: Double
    var lon: Double
    var radiusKm: Double
    var tiles: Int
    var created: Date
    var center: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

struct PackInfo: Identifiable {
    enum Status { case downloading, paused, complete, failed, tooBig }
    let id: String
    let context: PackContext
    var status: Status
    var progress: Double
    var bytes: UInt64
    var tilesDone: UInt64
    var error: String?
}

@MainActor
final class OfflinePackManager: ObservableObject {
    static let shared = OfflinePackManager()

    @Published private(set) var packs: [PackInfo] = []
    @Published private(set) var ready = false
    /// 截图用的示例数据
    var demo: [PackInfo]?

    private var raw: [String: MLNOfflinePack] = [:]
    private var errors: [String: String] = [:]
    private var tooBig = Set<String>()
    private var observers: [NSObjectProtocol] = []
    private var kvo: NSKeyValueObservation?
    private var started = false

    private init() {}

    /// 第一次打开离线地图相关画面时才启动 MapLibre 的离线库
    func start() {
        guard !started else { return }
        started = true
        OfflineMapSource.configureNetwork()
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .MLNOfflinePackProgressChanged, object: nil, queue: .main) { n in
            guard let p = n.object as? MLNOfflinePack else { return }
            MainActor.assumeIsolated { OfflinePackManager.shared.progressed(p) }
        })
        observers.append(nc.addObserver(forName: .MLNOfflinePackError, object: nil, queue: .main) { n in
            guard let p = n.object as? MLNOfflinePack else { return }
            let err = (n.userInfo?[MLNOfflinePackUserInfoKey.error] as? NSError)?.localizedDescription ?? LS("下载出错")
            MainActor.assumeIsolated { OfflinePackManager.shared.failed(p, err) }
        })
        kvo = MLNOfflineStorage.shared.observe(\.packs, options: [.initial, .new]) { _, _ in
            Task { @MainActor in OfflinePackManager.shared.reload() }
        }
    }

    private static func key(_ p: MLNOfflinePack) -> String? {
        guard let c = context(p) else { return nil }
        return "\(c.country)-\(LD(c.city))-\(Int(c.radiusKm))-\(Int(c.created.timeIntervalSince1970))"
    }

    private static func context(_ p: MLNOfflinePack) -> PackContext? {
        try? JSONDecoder().decode(PackContext.self, from: p.context)
    }

    private func reload() {
        var out: [PackInfo] = []
        raw = [:]
        for p in MLNOfflineStorage.shared.packs ?? [] {
            guard let k = Self.key(p), let c = Self.context(p) else { continue }
            raw[k] = p
            out.append(info(k, c, p))
            if p.state == .unknown { p.requestProgress() }
        }
        packs = out.sorted { $0.context.created > $1.context.created }
        ready = true
    }

    private func info(_ k: String, _ c: PackContext, _ p: MLNOfflinePack) -> PackInfo {
        let pr = p.progress
        let expected = max(pr.countOfResourcesExpected, 1)
        var status: PackInfo.Status
        switch p.state {
        case .complete: status = .complete
        case .active: status = .downloading
        case .invalid: status = .failed
        default: status = pr.countOfResourcesCompleted >= expected && pr.countOfResourcesExpected > 0 ? .complete : .paused
        }
        if errors[k] != nil && status != .complete { status = .failed }
        if tooBig.contains(k) { status = .tooBig }
        return PackInfo(id: k, context: c, status: status,
                        progress: min(1, Double(pr.countOfResourcesCompleted) / Double(expected)),
                        bytes: pr.countOfBytesCompleted, tilesDone: pr.countOfTilesCompleted, error: errors[k])
    }

    private func progressed(_ p: MLNOfflinePack) {
        guard let k = Self.key(p), let c = Self.context(p) else { return }
        let pr = p.progress
        // 守住 OpenFreeMap 的上限：超过 50 MB 或 3000 块就停下删掉
        if p.state == .active && (pr.countOfBytesCompleted > OfflineMapSource.maxBytes || pr.countOfTilesCompleted > UInt64(OfflineMapSource.maxTiles)) {
            p.suspend()
            tooBig.insert(k)
            MLNOfflineStorage.shared.removePack(p, withCompletionHandler: nil)
        }
        if let i = packs.firstIndex(where: { $0.id == k }) { packs[i] = info(k, c, p) }
    }

    private func failed(_ p: MLNOfflinePack, _ err: String) {
        guard let k = Self.key(p) else { return }
        errors[k] = err
        progressed(p)
    }

    var active: PackInfo? { packs.first { $0.status == .downloading } }
    var totalBytes: UInt64 { (demo ?? packs).reduce(0) { $0 + $1.bytes } }
    var list: [PackInfo] { demo ?? packs }

    /// 能覆盖这个位置的、已经下完的离线包
    func covering(_ p: GeoPoint) -> PackInfo? {
        (demo ?? packs).filter { $0.status == .complete }.first { Geo.distanceKm($0.context.center, p) <= $0.context.radiusKm * 0.85 }
    }

    func has(country: String, city: String) -> Bool {
        (demo ?? packs).contains { $0.context.country == country && $0.context.city == city && $0.status == .complete }
    }

    // MARK: 玩家操作

    /// 玩家点「下载」：先查上限，同一时间只下载一个城市
    func download(city: String, country: String, center: GeoPoint, radius: PackRadius) -> String? {
        start()
        guard NetworkStatus.shared.online else { return LS("现在没有网络，连上网再下载") }
        guard active == nil else { return LS("一次只下载一个城市，等这一个下完") }
        let est = OfflineMapSource.estimate(center: center, radiusKm: radius.rawValue)
        guard est.allowed else { return LS("这个范围太大了，换小一点的范围") }
        if packs.contains(where: { $0.context.country == country && $0.context.city == city && $0.context.radiusKm >= radius.rawValue && $0.status == .complete }) {
            return LS("{0}已经有这么大的离线地图了", city)
        }
        let region = MLNTilePyramidOfflineRegion(styleURL: OfflineMapSource.styleURL,
                                                 bounds: OfflineMapSource.bounds(center: center, radiusKm: radius.rawValue),
                                                 fromZoomLevel: OfflineMapSource.minZoom, toZoomLevel: OfflineMapSource.maxZoom)
        region.includesIdeographicGlyphs = false   // 中日韩文字用手机自带字体画，不用下载
        let ctx = PackContext(city: city, country: country, lat: center.lat, lon: center.lon,
                              radiusKm: radius.rawValue, tiles: est.tiles, created: Date())
        guard let data = try? JSONEncoder().encode(ctx) else { return LS("下载没能开始") }
        MLNOfflineStorage.shared.addPack(for: region, withContext: data) { pack, error in
            Task { @MainActor in
                if let pack { pack.resume() } else if error != nil { OfflinePackManager.shared.reload() }
            }
        }
        return nil
    }

    func pause(_ id: String) { raw[id]?.suspend(); refresh(id) }

    func resume(_ id: String) -> String? {
        guard NetworkStatus.shared.online else { return LS("现在没有网络") }
        guard active == nil || active?.id == id else { return LS("一次只下载一个城市") }
        errors[id] = nil
        raw[id]?.resume()
        refresh(id)
        return nil
    }

    func delete(_ id: String) {
        guard let p = raw[id] else { return }
        if p.state == .active { p.suspend() }
        MLNOfflineStorage.shared.removePack(p, withCompletionHandler: nil)
        tooBig.remove(id)
        errors[id] = nil
    }

    private func refresh(_ id: String) {
        guard let p = raw[id], let c = Self.context(p), let i = packs.firstIndex(where: { $0.id == id }) else { return }
        packs[i] = info(id, c, p)
    }

    /// 截图用：假装已经下好了几座城市
    func useDemo(_ cities: [(String, String, GeoPoint, PackRadius, PackInfo.Status, Double)]) {
        demo = cities.enumerated().map { i, c in
            let est = OfflineMapSource.estimate(center: c.2, radiusKm: c.3.rawValue)
            return PackInfo(id: "demo-\(i)", context: PackContext(city: c.0, country: c.1, lat: c.2.lat, lon: c.2.lon, radiusKm: c.3.rawValue,
                                                                  tiles: est.tiles, created: Date().addingTimeInterval(Double(-i) * 3600)),
                            status: c.4, progress: c.5, bytes: UInt64(est.megabytes * c.5 * 1_048_576), tilesDone: UInt64(Double(est.tiles) * c.5), error: nil)
        }
        objectWillChange.send()
    }
}

extension MLNOfflinePack: @unchecked Sendable {}

import SwiftUI
import MapKit
import UIKit

// MARK: - 苹果地图街区快照（1.7）
// 苹果不让第三方 app 下载离线地图，所以联网时把安全屋所在的街区、常走的航线
// 用 MKMapSnapshotter 拍成图片存在手机里。断网时追击画面和据点面板显示这些图，
// 航线卡片一直用缓存图（比实时地图凉快）。
// 图片按 Web 墨卡托的 MKMapRect 记位置，所以能把逃跑路线、出口准确地画在图上。

struct SnapshotEntry: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case city, route }
    var id: String                 // 缓存键
    var kind: Kind
    var title: String              // 「上海」「中国 → 巴西」
    var country: String
    var rect: [Double]             // MKMapRect：x, y, w, h
    var file: String
    var bytes: Int
    var created: Date
    var lastUsed: Date

    var mapRect: MKMapRect { MKMapRect(x: rect[0], y: rect[1], width: rect[2], height: rect[3]) }

    /// 把经纬度换成图片里的位置（图片原始比例下 0…1）
    func unit(_ c: CLLocationCoordinate2D) -> CGPoint {
        let p = MKMapPoint(c)
        let r = mapRect
        return CGPoint(x: (p.x - r.minX) / r.width, y: (p.y - r.minY) / r.height)
    }
}

@MainActor
final class MapSnapshotCache: ObservableObject {
    static let shared = MapSnapshotCache()

    static let autoKey = "darkcurrent.snapshots.auto"
    /// 最多存多少张、多大（超过就删最久没看的）
    static let maxEntries = 80
    static let maxBytes = 120 * 1_024 * 1_024
    /// 街区快照覆盖的边长（米）
    static let citySpan: Double = 6_500

    @Published private(set) var entries: [String: SnapshotEntry] = [:]
    @Published private(set) var working: String?

    private let dir: URL
    private let images = NSCache<NSString, UIImage>()
    private var running = false
    private var touched: [String: Date] = [:]

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("OfflineMaps/snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var ex = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        ex = ex.filter { $0.pathExtension == "json" }
        let dec = JSONDecoder()
        for u in ex {
            if let d = try? Data(contentsOf: u), let e = try? dec.decode(SnapshotEntry.self, from: d),
               FileManager.default.fileExists(atPath: dir.appendingPathComponent(e.file).path) {
                entries[e.id] = e
            }
        }
        images.countLimit = 24
    }

    var autoCache: Bool {
        get { UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoKey); objectWillChange.send() }
    }

    var totalBytes: Int { entries.values.reduce(0) { $0 + $1.bytes } }
    var cities: [SnapshotEntry] { entries.values.filter { $0.kind == .city }.sorted { $0.title < $1.title } }
    var routes: [SnapshotEntry] { entries.values.filter { $0.kind == .route }.sorted { $0.title < $1.title } }

    // MARK: 键

    static func cityKey(country: String, city: String) -> String { "city-\(country)-\(city)" }

    static func routeKey(_ r: RouteState) -> String {
        "route-\(r.origin)-\(r.dest)-\(r.mode.rawValue)-\(r.path.count)-\(Int(r.lengthKm))"
    }

    // MARK: 读

    func entry(_ key: String) -> SnapshotEntry? { entries[key] }

    /// 读图。只在内存里记下「刚看过」，不发通知（在视图刷新时调用也安全）
    func image(_ key: String) -> UIImage? {
        guard let e = entries[key] else { return nil }
        touched[key] = Date()
        if let i = images.object(forKey: key as NSString) { return i }
        guard let i = UIImage(contentsOfFile: dir.appendingPathComponent(e.file).path) else { return nil }
        images.setObject(i, forKey: key as NSString)
        return i
    }

    private func lastUsed(_ e: SnapshotEntry) -> Date { max(e.lastUsed, touched[e.id] ?? .distantPast) }

    /// 离某个位置最近、能覆盖它的街区快照
    func city(covering p: GeoPoint) -> SnapshotEntry? {
        let mp = MKMapPoint(p.coordinate)
        return entries.values.filter { $0.kind == .city && $0.mapRect.insetBy(dx: $0.mapRect.width * 0.2, dy: $0.mapRect.height * 0.2).contains(mp) }
            .min { a, b in
                let ca = MKMapPoint(x: a.mapRect.midX, y: a.mapRect.midY), cb = MKMapPoint(x: b.mapRect.midX, y: b.mapRect.midY)
                return mp.distance(to: ca) < mp.distance(to: cb)
            }
    }

    // MARK: 拍

    /// 游戏里需要的街区和航线：安全屋城市优先，然后是航线
    func wanted(_ e: GameEngine) -> [(key: String, job: Job)] {
        var out: [(String, Job)] = []
        var seen = Set<String>()
        // 灯塔现在所在的城市最先
        let here = e.state.agent.houseID
        let houses = e.state.safehouses.sorted { ($0.id == here ? 0 : 1, $0.id) < ($1.id == here ? 0 : 1, $1.id) }
        for h in houses {
            let city = h.city ?? LD(e.name(h.country))
            let k = Self.cityKey(country: h.country, city: city)
            guard !seen.contains(k) else { continue }
            seen.insert(k)
            let p = h.point ?? e.world.country(h.country)?.labelPoint
            if let p { out.append((k, .city(title: city, country: h.country, center: p))) }
        }
        for r in e.state.routes.sorted(by: { $0.trips > $1.trips }) {
            let k = Self.routeKey(r)
            guard !seen.contains(k), r.path.count > 1 else { continue }
            seen.insert(k)
            out.append((k, .route(title: "\(LD(e.name(r.origin))) → \(LD(e.name(r.dest)))", country: r.origin, path: r.path)))
        }
        return out
    }

    enum Job {
        case city(title: String, country: String, center: GeoPoint)
        case route(title: String, country: String, path: [GeoPoint])
    }

    /// 联网时补拍缺的快照。一次最多拍 limit 张，一张一张来，省电模式和断网时不拍。
    func refresh(for e: GameEngine, limit: Int = 4, force: Bool = false) async {
        guard force || autoCache, !running, NetworkStatus.shared.online else { return }
        guard force || EnergyMonitor.shared.effective != .saver else { return }
        running = true
        defer { running = false; working = nil }
        var done = 0
        for (k, job) in wanted(e) where entries[k] == nil {
            if done >= limit || Task.isCancelled || !NetworkStatus.shared.online { break }
            switch job {
            case .city(let t, _, _), .route(let t, _, _): working = t
            }
            if await take(k, job) { done += 1 }
            // 两张之间歇一下，别让手机发热
            try? await Task.sleep(nanoseconds: 600_000_000)
        }
        trim()
    }

    /// 手动缓存一座城市（据点面板里的按钮）
    @discardableResult
    func cacheCity(title: String, country: String, center: GeoPoint, force: Bool = false) async -> Bool {
        let k = Self.cityKey(country: country, city: title)
        guard force || NetworkStatus.shared.online else { return false }
        if entries[k] != nil { return true }
        working = title
        defer { working = nil }
        let ok = await take(k, .city(title: title, country: country, center: center))
        trim()
        return ok
    }

    @discardableResult
    private func take(_ key: String, _ job: Job) async -> Bool {
        let opt = MKMapSnapshotter.Options()
        let title: String, country: String, kind: SnapshotEntry.Kind
        switch job {
        case .city(let t, let c, let center):
            title = t; country = c; kind = .city
            let ppm = MKMapPointsPerMeterAtLatitude(center.lat)
            let side = Self.citySpan * ppm
            let mp = MKMapPoint(center.coordinate)
            opt.mapRect = MKMapRect(x: mp.x - side / 2, y: mp.y - side / 2, width: side, height: side)
            opt.size = CGSize(width: 820, height: 820)
            let cfg = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            cfg.pointOfInterestFilter = .excludingAll
            opt.preferredConfiguration = cfg
            opt.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        case .route(let t, let c, let path):
            title = t; country = c; kind = .route
            let lons = path.map(\.lon)
            guard let lo = lons.min(), let hi = lons.max(), hi - lo < 170 else { return false }   // 跨日期变更线的不拍
            var r = MKMapRect.null
            for p in path { let m = MKMapPoint(p.coordinate); r = r.union(MKMapRect(x: m.x, y: m.y, width: 0, height: 0)) }
            // 16:9，四周留白
            let pad = max(r.width, r.height) * 0.12 + 20_000
            r = r.insetBy(dx: -pad, dy: -pad)
            let aspect = 16.0 / 9.0
            if r.width / r.height < aspect {
                let w = r.height * aspect; r = MKMapRect(x: r.midX - w / 2, y: r.minY, width: w, height: r.height)
            } else {
                let h = r.width / aspect; r = MKMapRect(x: r.minX, y: r.midY - h / 2, width: r.width, height: h)
            }
            opt.mapRect = r
            opt.size = CGSize(width: 640, height: 360)
            opt.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
        }
        opt.scale = 2
        let snapshotter = MKMapSnapshotter(options: opt)
        let shot: MKMapSnapshotter.Snapshot? = await withCheckedContinuation { cont in
            snapshotter.start(with: .global(qos: .utility)) { s, _ in cont.resume(returning: s) }
        }
        guard let shot, let data = shot.image.jpegData(compressionQuality: 0.78) else { return false }
        let file = key.replacingOccurrences(of: "/", with: "_").addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? UUID().uuidString
        let name = "\(file).jpg"
        do { try data.write(to: dir.appendingPathComponent(name), options: .atomic) } catch { return false }
        let r = opt.mapRect
        let e = SnapshotEntry(id: key, kind: kind, title: title, country: country,
                              rect: [r.origin.x, r.origin.y, r.size.width, r.size.height],
                              file: name, bytes: data.count, created: Date(), lastUsed: Date())
        entries[key] = e
        images.setObject(shot.image, forKey: key as NSString)
        save(e)
        return true
    }

    private func save(_ e: SnapshotEntry) {
        guard let d = try? JSONEncoder().encode(e) else { return }
        try? d.write(to: dir.appendingPathComponent(e.file + ".json"), options: .atomic)
    }

    func remove(_ key: String) {
        guard let e = entries[key] else { return }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(e.file))
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(e.file + ".json"))
        images.removeObject(forKey: key as NSString)
        touched[key] = nil
        entries[key] = nil
    }

    func clear() { for k in Array(entries.keys) { remove(k) } }

    /// 超出数量或大小时，删最久没看的
    private func trim() {
        var list = entries.values.sorted { lastUsed($0) < lastUsed($1) }
        var total = totalBytes
        while (list.count > Self.maxEntries || total > Self.maxBytes), let first = list.first {
            total -= first.bytes
            remove(first.id)
            list.removeFirst()
        }
    }
}

// MARK: - 显示

/// 把一张快照铺满（裁切居中），并给出经纬度 → 画面坐标的换算
struct SnapshotFrame {
    let entry: SnapshotEntry
    let imageRect: CGRect

    init(entry: SnapshotEntry, imageSize: CGSize, in size: CGSize) {
        self.entry = entry
        let s = max(size.width / imageSize.width, size.height / imageSize.height)
        let w = imageSize.width * s, h = imageSize.height * s
        imageRect = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    func point(_ c: CLLocationCoordinate2D) -> CGPoint {
        let u = entry.unit(c)
        return CGPoint(x: imageRect.minX + u.x * imageRect.width, y: imageRect.minY + u.y * imageRect.height)
    }
}

/// 航线缩略图：缓存的卫星图上画出航线
struct RouteSnapshotThumb: View {
    let route: RouteState
    let tint: Color
    @ObservedObject private var cache = MapSnapshotCache.shared

    var body: some View {
        let key = MapSnapshotCache.routeKey(route)
        if let e = cache.entry(key), let img = cache.image(key) {
            Canvas { ctx, size in
                let f = SnapshotFrame(entry: e, imageSize: img.size, in: size)
                ctx.draw(Image(uiImage: img), in: f.imageRect)
                var p = Path()
                for (i, g) in route.path.enumerated() {
                    let q = f.point(g.coordinate)
                    i == 0 ? p.move(to: q) : p.addLine(to: q)
                }
                ctx.stroke(p, with: .color(.black.opacity(0.45)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                ctx.stroke(p, with: .color(tint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                for g in [route.path.first, route.path.last].compactMap({ $0 }) {
                    let q = f.point(g.coordinate)
                    ctx.fill(Path(ellipseIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8)), with: .color(.white))
                }
            }
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
            .overlay(alignment: .bottomTrailing) {
                Label(LS("离线可看"), systemImage: "arrow.down.circle.fill").font(.caption2.weight(.semibold)).glassText()
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .gameCapsule(tint: nil)
                    .padding(6)
            }
        }
    }
}

/// 城市街区缩略图
struct CitySnapshotThumb: View {
    let country: String
    let city: String
    var height: CGFloat = 110
    @ObservedObject private var cache = MapSnapshotCache.shared

    var body: some View {
        let key = MapSnapshotCache.cityKey(country: country, city: city)
        if let img = cache.entry(key) != nil ? cache.image(key) : nil {
            Image(uiImage: img).resizable().scaledToFill()
                .frame(maxWidth: .infinity).frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                .overlay(alignment: .center) {
                    Image(systemName: "house.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(Circle().fill(GameColor.purple))
                        .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                        .shadow(color: GameColor.purple, radius: 6)
                }
        }
    }
}

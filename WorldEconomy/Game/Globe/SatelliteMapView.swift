import SwiftUI
import MapKit
import UIKit
import Network

// MARK: - 苹果地图 3D 卫星地球
// 用 MapKit 的真实卫星影像和立体地形做游戏地图：缩远是一颗地球，放大能看到港口和城市。
// 航线、船、飞机、安全屋、灯塔和包围圈都画在上面，标记用玻璃质感。
// 没有网络时自动退回离线的 SceneKit 地球（GameMapView 负责切换）。

/// 网络状态：没网就用离线地球
@MainActor
final class NetworkStatus: ObservableObject {
    static let shared = NetworkStatus()
    @Published private(set) var online = true
    private let monitor = NWPathMonitor()

    /// 截图和测试用：启动参数 -offline 假装断网
    static let simulatedOffline = ProcessInfo.processInfo.arguments.contains("-offline")

    private init() {
        if Self.simulatedOffline { online = false; return }
        monitor.pathUpdateHandler = { path in
            let ok = path.status == .satisfied
            Task { @MainActor in NetworkStatus.shared.online = ok }
        }
        monitor.start(queue: DispatchQueue(label: "darkcurrent.network"))
    }
}

/// 游戏地图：默认苹果卫星图，没网或者玩家选了离线时用 SceneKit 地球
struct GameMapView: View {
    @ObservedObject var controller: GameController
    @ObservedObject private var net = NetworkStatus.shared
    @AppStorage(GameMapView.modeKey) private var mode = "apple"

    static let modeKey = "darkcurrent.mapMode"

    var body: some View {
        if mode == "apple" && net.online {
            SatelliteMapView(controller: controller)
        } else {
            GlobeView(controller: controller)
        }
    }
}

struct SatelliteMapView: UIViewRepresentable {
    @ObservedObject var controller: GameController

    func makeCoordinator() -> SatelliteMapCoordinator { SatelliteMapCoordinator(controller: controller) }

    func makeUIView(context: Context) -> MKMapView {
        let v = MKMapView(frame: .zero)
        v.preferredConfiguration = SatelliteMapCoordinator.configuration(for: controller.energyMode)
        v.showsCompass = false
        v.showsScale = false
        v.isPitchEnabled = true
        v.isRotateEnabled = true
        v.pointOfInterestFilter = .excludingAll
        v.backgroundColor = .black
        v.delegate = context.coordinator
        v.register(GlassMarkerView.self, forAnnotationViewWithReuseIdentifier: GlassMarkerView.reuseID)
        v.register(PlaceMarkerView.self, forAnnotationViewWithReuseIdentifier: PlaceMarkerView.reuseID)
        context.coordinator.attach(v)
        return v
    }

    func updateUIView(_ v: MKMapView, context: Context) {
        context.coordinator.sync()
    }

    static func dismantleUIView(_ v: MKMapView, coordinator: SatelliteMapCoordinator) {
        coordinator.detach()
    }
}

// MARK: - 标注

final class GameAnnotation: NSObject, MKAnnotation {
    enum Kind: Equatable {
        case country(String)
        case vehicle(routeID: Int)
        case bubble(Int)
        case safehouse(String)
        /// 1.10：每样建筑各有一个标记
        case facility(Int)
        case house(Int)
        /// 1.11：港口海关排队点（国家）
        case customs(String)
        /// 1.12：你的基地、AI 商会的基地
        case base(Int)
        case rivalBase(Int)
        case beacon
        case hq
        case station
    }

    let kind: Kind
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var symbol: String
    var tint: UIColor
    var label: String?
    var progress: Double?      // 国家标记外圈：渗透率
    var size: CGFloat

    init(kind: Kind, coordinate: CLLocationCoordinate2D, symbol: String, tint: UIColor, label: String? = nil, progress: Double? = nil, size: CGFloat = 30) {
        self.kind = kind
        self.coordinate = coordinate
        self.symbol = symbol
        self.tint = tint
        self.label = label
        self.progress = progress
        self.size = size
    }
}

/// 城市、港口、机场（拉近地图时按重要程度显示）
final class PlaceAnnotation: NSObject, MKAnnotation {
    let place: PlaceDef
    let coordinate: CLLocationCoordinate2D
    var title: String? { LD(place.name) }
    init(_ p: PlaceDef) {
        place = p
        coordinate = p.point.coordinate
    }
}

final class RouteOverlay: MKPolyline {
    var routeID = 0
    var color: UIColor = .white
    var dashed = false
    var glow = false
    /// 1.11：线的粗细跟流量走
    var width: CGFloat = 2.2
}

/// 1.11：国内分销线（落地城市到你在这个国家的其他城市）
final class DistributionOverlay: MKPolyline {}

final class HuntRingOverlay: MKCircle {}

/// 1.9：国家的领土（以首都为中心的圆）
final class TerritoryOverlay: MKCircle {
    var color: UIColor = .white
    var mine = false
}

// MARK: - 玻璃标记

final class GlassMarkerView: MKAnnotationView {
    static let reuseID = "glass"

    private let glass = UIVisualEffectView(effect: nil)
    private let icon = UIImageView()
    private let text = UILabel()
    private let ring = CAShapeLayer()
    private let ringTrack = CAShapeLayer()
    private var pulsing = false

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        collisionMode = .circle
        backgroundColor = .clear
        glass.clipsToBounds = true
        addSubview(glass)
        icon.contentMode = .scaleAspectFit
        addSubview(icon)
        text.font = .systemFont(ofSize: 10, weight: .bold)
        text.textColor = .white
        text.textAlignment = .center
        addSubview(text)
        ringTrack.fillColor = UIColor.clear.cgColor
        ringTrack.strokeColor = UIColor.white.withAlphaComponent(0.18).cgColor
        ringTrack.lineWidth = 2
        layer.addSublayer(ringTrack)
        ring.fillColor = UIColor.clear.cgColor
        ring.lineWidth = 2.2
        ring.lineCap = .round
        layer.addSublayer(ring)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    /// 呼吸动画会让地图每帧重新合成，只有「流畅」档一直呼吸，其他档呼吸几下就停
    static var continuousPulse = false

    /// 文字阴影直接画进字里，不用图层阴影（图层阴影每帧都要额外渲染一遍）
    static func shadowed(_ s: String?, font: UIFont, color: UIColor = .white) -> NSAttributedString? {
        guard let s else { return nil }
        let sh = NSShadow()
        sh.shadowColor = UIColor.black.withAlphaComponent(0.75)
        sh.shadowBlurRadius = 2
        sh.shadowOffset = .zero
        return NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .shadow: sh])
    }

    required init?(coder: NSCoder) { fatalError() }

    override var annotation: MKAnnotation? {
        didSet { configure() }
    }

    func configure() {
        guard let a = annotation as? GameAnnotation else { return }
        let d = a.size
        let hasLabel = a.label != nil
        text.attributedText = Self.shadowed(a.label, font: text.font)
        let w = hasLabel ? max(d, min(180, text.intrinsicContentSize.width) + d * 0.9 + 4) : d
        frame = CGRect(x: 0, y: 0, width: w, height: d)
        glass.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: d / 2).cgPath
        glass.layer.cornerRadius = d / 2
        glass.layer.cornerCurve = .continuous
        Self.styleGlass(glass, tint: a.tint, interactive: true)
        glass.layer.borderWidth = 0.8
        glass.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
        layer.shadowOpacity = Self.liveGlass ? 0.35 : 0

        let cfg = UIImage.SymbolConfiguration(pointSize: d * 0.42, weight: .bold)
        icon.image = UIImage(systemName: a.symbol, withConfiguration: cfg)?.withTintColor(a.tint, renderingMode: .alwaysOriginal)
        let iconSide = d * 0.56
        icon.frame = CGRect(x: (d - iconSide) / 2, y: (d - iconSide) / 2, width: iconSide, height: iconSide)
        if hasLabel {
            text.isHidden = false
            text.frame = CGRect(x: d * 0.78, y: 0, width: w - d * 0.9, height: d)
            text.textAlignment = .left
        } else {
            text.isHidden = true
        }

        if let p = a.progress {
            let r = d / 2 + 2.5
            let c = CGPoint(x: d / 2, y: d / 2)
            let full = UIBezierPath(arcCenter: c, radius: r, startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true)
            ringTrack.path = full.cgPath
            ring.path = full.cgPath
            ring.strokeColor = a.tint.cgColor
            ring.strokeEnd = CGFloat(max(0.02, min(1, p)))
            ring.isHidden = false
            ringTrack.isHidden = false
        } else {
            ring.isHidden = true
            ringTrack.isHidden = true
        }
        centerOffset = .zero
        displayPriority = priority(a.kind)
        zPriority = MKAnnotationViewZPriority(rawValue: zValue(a.kind))
        setPulse(a.kind == .beacon, forever: Self.continuousPulse)
    }

    private func priority(_ k: GameAnnotation.Kind) -> MKFeatureDisplayPriority {
        switch k {
        case .beacon, .hq, .vehicle, .bubble, .station: return .required
        case .safehouse, .facility, .house, .customs, .base, .rivalBase: return .defaultHigh
        case .country: return MKFeatureDisplayPriority(rawValue: 700)
        }
    }

    private func zValue(_ k: GameAnnotation.Kind) -> Float {
        switch k {
        case .beacon: return 1000
        case .bubble: return 900
        case .vehicle: return 800
        case .hq, .station: return 700
        case .base: return 640
        case .rivalBase: return 620
        case .safehouse, .house: return 600
        case .facility: return 580
        case .customs: return 560
        case .country: return 100
        }
    }

    private var pulseForever = false
    private func setPulse(_ on: Bool, forever: Bool) {
        guard on != pulsing || (on && forever != pulseForever) else { return }
        pulsing = on
        pulseForever = forever
        layer.removeAnimation(forKey: "pulse")
        if on {
            let a = CABasicAnimation(keyPath: "transform.scale")
            a.fromValue = 0.94
            a.toValue = 1.12
            a.duration = 0.8
            a.autoreverses = true
            a.repeatCount = forever ? .infinity : 3
            a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(a, forKey: "pulse")
        }
    }

    /// 1.20：地图标记用不用实时玻璃。实时玻璃每个标记都要把背后的卫星图实时模糊一遍，
    /// 地图上两三百个标记、船每秒挪几次时，这是发热的大头。均衡和省电档改成画出来的玻璃：
    /// 半透明的底色带一点颜色、顶部一道高光、一圈亮边，看着像玻璃，但不做实时模糊。
    static var liveGlass = false

    static func styleGlass(_ g: UIVisualEffectView, tint: UIColor, interactive: Bool) {
        let sheen = (g.contentView.layer.sublayers ?? []).first { $0.name == "sheen" } as? CAGradientLayer
        if liveGlass {
            g.effect = glassEffect(tint: tint, interactive: interactive)
            g.contentView.backgroundColor = nil
            sheen?.isHidden = true
            return
        }
        g.effect = nil
        var r: CGFloat = 0, gr: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        tint.getRed(&r, green: &gr, blue: &b, alpha: &a)
        // 深色底上叠两成多的颜色
        let k: CGFloat = 0.24
        g.contentView.backgroundColor = UIColor(red: 0.07 * (1 - k) + r * k, green: 0.08 * (1 - k) + gr * k, blue: 0.11 * (1 - k) + b * k, alpha: 0.72)
        let s = sheen ?? {
            let l = CAGradientLayer()
            l.name = "sheen"
            l.colors = [UIColor.white.withAlphaComponent(0.30).cgColor, UIColor.white.withAlphaComponent(0.04).cgColor, UIColor.clear.cgColor]
            l.locations = [0, 0.45, 1]
            g.contentView.layer.addSublayer(l)
            return l
        }()
        s.isHidden = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        s.frame = g.bounds
        s.cornerRadius = g.layer.cornerRadius
        CATransaction.commit()
    }

    static func glassEffect(tint: UIColor, interactive: Bool = true) -> UIVisualEffect {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let g = UIGlassEffect()
            g.tintColor = tint.withAlphaComponent(0.28)
            g.isInteractive = interactive
            return g
        }
        #endif
        return UIBlurEffect(style: .systemUltraThinMaterialDark)
    }
}

// MARK: - 地点标记（小号玻璃胶囊：图标 + 名字）

final class PlaceMarkerView: MKAnnotationView {
    static let reuseID = "place"

    private let glass = UIVisualEffectView(effect: nil)
    private let icon = UIImageView()
    private let text = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        collisionMode = .rectangle
        backgroundColor = .clear
        glass.clipsToBounds = true
        addSubview(glass)
        icon.contentMode = .scaleAspectFit
        addSubview(icon)
        text.font = .systemFont(ofSize: 10, weight: .semibold)
        text.textColor = .white
        addSubview(text)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var annotation: MKAnnotation? { didSet { configure() } }

    func configure() {
        guard let a = annotation as? PlaceAnnotation else { return }
        let p = a.place
        let tint: UIColor
        switch p.kind {
        case .city: tint = p.capital ? GamePalette.amber : .white
        case .port: tint = GamePalette.mint
        case .airport: tint = GamePalette.sky
        }
        let h: CGFloat = 20
        text.attributedText = GlassMarkerView.shadowed(LD(p.name), font: text.font)
        let tw = min(150, text.intrinsicContentSize.width)
        frame = CGRect(x: 0, y: 0, width: h + tw + 8, height: h)
        glass.frame = bounds
        glass.layer.cornerRadius = h / 2
        glass.layer.cornerCurve = .continuous
        GlassMarkerView.styleGlass(glass, tint: tint, interactive: false)
        glass.layer.borderWidth = 0.6
        glass.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        let cfg = UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        icon.image = UIImage(systemName: p.symbol, withConfiguration: cfg)?.withTintColor(tint, renderingMode: .alwaysOriginal)
        icon.frame = CGRect(x: 5, y: 4, width: 12, height: 12)
        text.frame = CGRect(x: h, y: 0, width: tw, height: h)
        centerOffset = .zero
        // 大城市、首都、大港口和枢纽机场先出现，小地方在拉近后才挤得进来
        displayPriority = MKFeatureDisplayPriority(rawValue: Float(150 + 500 * p.importance))
        zPriority = MKAnnotationViewZPriority(rawValue: Float(50 + 40 * p.importance))
    }
}

// MARK: - 协调器

@MainActor
final class SatelliteMapCoordinator: NSObject, MKMapViewDelegate {
    /// 测试用：地图上现在有多少个标注
    static var markCount = 0
    /// 1.20.1：地图上有多少条线（发热记录用）
    static var overlayCount = 0
    /// 1.20.1：圆圈（领土、包围圈）要不要画虚线：只在流畅档
    static var dashedCircles = false
    weak var controller: GameController?
    private weak var map: MKMapView?
    private var link: CADisplayLink?

    private var lastStructure = -1
    private var lastSelected: String?
    private var countryMarks: [String: GameAnnotation] = [:]
    private var vehicles: [Int: GameAnnotation] = [:]
    private var bubbles: [Int: GameAnnotation] = [:]
    private var agentMarks: [GameAnnotation] = []
    /// 1.20.1：据点标记按内容记下来，只换真的变了的那几个
    private var agentMarkByKey: [String: GameAnnotation] = [:]
    private var distSig = ""
    private var lastStaticMove: CFTimeInterval = 0
    private var staticVehicleCount = -1
    private var routeOverlays: [Int: (sig: String, overlays: [RouteOverlay])] = [:]
    private var distOverlays: [DistributionOverlay] = []
    private var lastFlowSig = ""
    private var routeGeo: [Int: (points: [GeoPoint], cumulative: [Double])] = [:]
    private var ring: HuntRingOverlay?
    private var territories: [TerritoryOverlay] = []
    private var territorySig = ""
    private var ringSig = ""
    private var placedCamera = false
    private var placeMarks: [Int: PlaceAnnotation] = [:]
    private var agentSig = ""
    private var energy: EnergyMode?
    private var linkHz: Float = 0
    /// 相机高于这个距离时不显示城市、港口和机场（整个地球看太挤）
    static let placesMaxDistance: CLLocationDistance = 7_000_000

    init(controller: GameController) {
        self.controller = controller
        super.init()
    }

    func attach(_ v: MKMapView) {
        map = v
        HeatRecorder.mapKind = "apple"
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
        tap.cancelsTouchesInView = false
        v.addGestureRecognizer(tap)
        let l = CADisplayLink(target: SatelliteLinkProxy(self), selector: #selector(SatelliteLinkProxy.tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        sync()
    }

    func detach() {
        link?.invalidate()
        link = nil
    }

    // MARK: 相机

    private func placeCamera(_ e: GameEngine) {
        guard let v = map, !placedCamera, let hq = e.world.country(e.state.hq) else { return }
        placedCamera = true
        let cam = MKMapCamera(lookingAtCenter: hq.labelPoint.coordinate, fromDistance: 16_000_000, pitch: 0, heading: 0)
        v.setCamera(cam, animated: false)
    }

    private func focus(on p: GeoPoint) {
        guard let v = map else { return }
        let dist = min(v.camera.centerCoordinateDistance, 9_000_000)
        let cam = MKMapCamera(lookingAtCenter: p.coordinate, fromDistance: max(4_500_000, dist), pitch: v.camera.pitch, heading: v.camera.heading)
        v.setCamera(cam, animated: true)
    }

    // MARK: 点击

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        guard let v = map, let c = controller else { return }
        let pt = g.location(in: v)
        // 点在标记上的交给 didSelect
        if let hit = v.hitTest(pt, with: nil), hit is GlassMarkerView || hit is PlaceMarkerView || hit.superview is PlaceMarkerView || hit.superview is GlassMarkerView { return }
        // 1.9：点在航线附近就弹出航线面板
        if let e = c.engine, let rid = routeNear(pt, in: v, e) {
            c.selectedRoute = c.selectedRoute == rid ? nil : rid
            return
        }
        c.selectedRoute = nil
        c.selectedPlace = nil
        let coord = v.convert(pt, toCoordinateFrom: v)
        let geo = GeoPoint(lat: coord.latitude, lon: coord.longitude)
        let country = c.world.countryAt(geo)?.id
        c.selectedCountry = (country == c.selectedCountry) ? nil : country
    }

    /// 离点击位置 22 点以内的航线（跨日期变更线的长跳段不算）
    private func routeNear(_ p: CGPoint, in v: MKMapView, _ e: GameEngine) -> Int? {
        let r = v.region
        var best: (id: Int, d: CGFloat)? = nil
        for route in e.state.routes {
            let step = max(1, route.path.count / 160)
            var prev: CGPoint? = nil
            var i = 0
            while i < route.path.count {
                let g = route.path[i]
                i += step
                // 视野外很远的点不投影
                guard abs(g.lat - r.center.latitude) < r.span.latitudeDelta * 1.5 + 5 else { prev = nil; continue }
                let q = v.convert(g.coordinate, toPointTo: v)
                if let a = prev, hypot(q.x - a.x, q.y - a.y) < 400 {
                    let d = GlobeCoordinator.segmentDistance(p, a, q)
                    if d < 22 && d < (best?.d ?? .infinity) { best = (route.id, d) }
                }
                prev = q
            }
        }
        return best?.id
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        updatePlaces()
    }

    /// 按当前视野放上城市、港口、机场：最多 360 个，越重要越优先
    private func updatePlaces() {
        guard let v = map else { return }
        guard v.camera.centerCoordinateDistance < Self.placesMaxDistance else {
            if !placeMarks.isEmpty { v.removeAnnotations(Array(placeMarks.values)); placeMarks = [:] }
            return
        }
        let r = v.region
        let latLo = r.center.latitude - r.span.latitudeDelta * 0.6, latHi = r.center.latitude + r.span.latitudeDelta * 0.6
        let lonHalf = min(180, r.span.longitudeDelta * 0.6)
        func inView(_ p: GeoPoint) -> Bool {
            guard p.lat >= latLo && p.lat <= latHi else { return false }
            var d = abs(p.lon - r.center.longitude)
            if d > 180 { d = 360 - d }
            return d <= lonHalf
        }
        let cap = controller?.energyMode.placeCap ?? 150
        let want = PlacesData.shared.all.filter { inView($0.point) }.sorted { $0.importance > $1.importance }.prefix(cap)
        let wantIDs = Set(want.map(\.id))
        let gone = placeMarks.filter { !wantIDs.contains($0.key) }
        if !gone.isEmpty {
            v.removeAnnotations(Array(gone.values))
            for k in gone.keys { placeMarks[k] = nil }
        }
        var add: [PlaceAnnotation] = []
        for p in want where placeMarks[p.id] == nil {
            let a = PlaceAnnotation(p)
            placeMarks[p.id] = a
            add.append(a)
        }
        if !add.isEmpty { v.addAnnotations(add) }
    }

    func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
        mapView.deselectAnnotation(annotation, animated: false)
        if let pa = annotation as? PlaceAnnotation, let c = controller {
            // 1.10：左上角显示城市名和国旗
            let p = pa.place
            let ref = PlaceRef.from(p)
            c.selectedPlace = (c.selectedPlace == ref) ? nil : ref
            return
        }
        guard let a = annotation as? GameAnnotation, let c = controller, let e = c.engine else { return }
        switch a.kind {
        case .bubble(let id):
            c.collect(bubble: id)
        case .country(let id), .safehouse(let id):
            c.selectedPlace = nil
            c.selectedCountry = (c.selectedCountry == id) ? nil : id
        case .facility(let id):
            if let f = e.facilities.first(where: { $0.id == id }) {
                let name = e.cfg.business.facility(f.kind)?.name
                c.selectedPlace = PlaceRef(name: f.city, country: f.country, kindName: name)
            }
        case .house(let id):
            if let h = e.state.safehouses.first(where: { $0.id == id }) {
                if let city = h.city { c.selectedPlace = PlaceRef(name: city, country: h.country, kindName: LS("安全屋")) }
                else { c.selectedCountry = h.country }
            }
        case .hq:
            c.selectedCountry = e.state.hq
        case .beacon:
            if UIStyle.mapFirst { c.requestedSheet = .agent } else { c.selectedCountry = e.state.agent.location }
        case .customs(let id):
            c.selectedCountry = id
            c.requestedSheet = .flow(.customs)
        case .base(let id):
            if let b = e.base(id) { c.selectedCountry = b.country }
            c.requestedSheet = .base(id)
        case .rivalBase(let id):
            if let rb = e.rivalBases.first(where: { $0.id == id }) {
                c.selectedPlace = PlaceRef(name: rb.city, country: rb.country, kindName: LS("{0}的基地", e.rival(rb.rival)?.short ?? LS("对手")))
            }
        case .station:
            c.showToast(LS("{0}：在「帝国 · 江湖」里和它做生意", e.exDef.alien.stationName))
        case .vehicle(let rid):
            if e.state.routes.contains(where: { $0.id == rid }) { c.selectedRoute = rid }
        }
    }

    // MARK: 每帧

    fileprivate func step() {
        guard let c = controller, let e = c.engine, c.advancing else { return }
        moveVehicles(e)
    }

    static func configuration(for mode: EnergyMode) -> MKMapConfiguration {
        // 测试开关：-dcForceElevation 1 强制立体地形（只在量耗电时用）
        let elev = mode.realisticElevation || UserDefaults.standard.bool(forKey: "dcForceElevation")
        return MKImageryMapConfiguration(elevationStyle: elev ? .realistic : .flat)
    }

    func sync() {
        guard let c = controller else { return }
        // 只有时间在走、船和飞机真的在动时才逐帧刷新；暂停或看面板时地图完全静止
        let mode = c.energyMode
        // 1.20.1：船不动时（省电档默认）逐帧刷新整个关掉，船每 20 秒挪一次位置
        let moving = ShipMotion.moving(mode)
        link?.isPaused = !c.advancing || !moving
        if !moving, c.advancing, let e = c.engine, CACurrentMediaTime() - lastStaticMove > 20 {
            lastStaticMove = CACurrentMediaTime()
            moveVehicles(e)
        }
        if mode != energy {
            let first = energy == nil
            energy = mode
            GlassMarkerView.continuousPulse = mode == .smooth
            Self.dashedCircles = mode == .smooth
            territorySig = ""; ringSig = ""   // 圆圈按新档位重画
            GlassMarkerView.liveGlass = mode.liveMarkerGlass || UserDefaults.standard.bool(forKey: "dcForceLiveGlass")
            agentSig = ""   // 灯塔的呼吸方式变了，重建一次
            distSig = ""    // 分销线条数上限跟档位走
            lastStructure = -1   // 航线按新档位重画（发光线、粗细）
            if !first, let v = map {
                // 已经在地图上的标记按新档位重新画一次玻璃
                for a in v.annotations {
                    if let gv = v.view(for: a) as? GlassMarkerView { gv.configure() }
                    if let pv = v.view(for: a) as? PlaceMarkerView { pv.configure() }
                }
            }
            if let l = link, linkHz != mode.vehicleHz {
                linkHz = mode.vehicleHz
                l.preferredFrameRateRange = CAFrameRateRange(minimum: min(4, linkHz), maximum: linkHz, preferred: linkHz)
            }
            if !first, let v = map {
                v.preferredConfiguration = Self.configuration(for: mode)
                updatePlaces()
            }
        }
        // 1.17：AI 代管挂着没人看、或开着面板时，船和飞机每秒只挪 4 次
        let hz = (c.autoIdle || c.viewingPanel) ? min(2, mode.vehicleHz) : mode.vehicleHz
        if let l = link, linkHz != hz {
            linkHz = hz
            l.preferredFrameRateRange = CAFrameRateRange(minimum: min(4, hz), maximum: hz, preferred: hz)
        }
        guard let e = c.engine else { return }
        placeCamera(e)
        // 1.10：演示或别处要求把镜头拉到某座城市
        if let f = c.pendingFocus, let v = map {
            c.pendingFocus = nil
            v.setCamera(MKMapCamera(lookingAtCenter: f.point.coordinate, fromDistance: f.distance, pitch: 0, heading: 0), animated: false)
        }
        let fsig = e.mapFlowSig(rich: mode == .smooth)
        if fsig != lastFlowSig { lastFlowSig = fsig; rebuild(e, selected: c.selectedCountry) }
        if c.structureVersion != lastStructure || c.selectedCountry != lastSelected {
            // 点的是城市或建筑时，镜头留在原地，不跳去国家中心
            if c.selectedCountry != lastSelected, let sel = c.selectedCountry, c.selectedPlace?.country != sel, let d = c.world.country(sel) {
                focus(on: d.labelPoint)
            }
            lastStructure = c.structureVersion
            lastSelected = c.selectedCountry
            rebuild(e, selected: c.selectedCountry)
        }
    }

    private func rebuild(_ e: GameEngine, selected: String?) {
        guard let v = map else { return }
        PerfProbe.count(.rebuild)

        // 航线
        let ids = Set(e.state.routes.map(\.id))
        for (id, entry) in routeOverlays where !ids.contains(id) {
            v.removeOverlays(entry.overlays)
            routeOverlays[id] = nil
            routeGeo[id] = nil
            if let a = vehicles[id] { v.removeAnnotation(a); vehicles[id] = nil }
        }
        // 1.20：省电的画线方式——均衡和省电档不画外面那圈发光的粗线（航线条数减半），
        // 流量变化时线不跟着变粗细（以前流量一变就把整条线拆了重画），线上的点最多留 160 个
        let rich = controller?.energyMode == .smooth
        for r in e.state.routes {
            let tier = e.flowTier(r.id)
            let sig = "\(r.path.count)-\(r.path.first?.lat ?? 0)-\(r.path.last?.lon ?? 0)-\(r.lengthKm)-\(r.smuggling)-\(rich ? tier : -1)-\(rich)"
            if routeOverlays[r.id]?.sig == sig { continue }
            if let old = routeOverlays[r.id] { v.removeOverlays(old.overlays) }
            let color = GamePalette.color(for: r)
            var ovs: [RouteOverlay] = []
            for seg in Self.splitAtAntimeridian(Self.thinned(r.path, max: 160)) where seg.count > 1 {
                for glow in (rich ? [true, false] : [false]) {
                    let o = RouteOverlay(coordinates: seg, count: seg.count)
                    o.routeID = r.id
                    o.color = color
                    o.dashed = r.smuggling && !glow
                    o.glow = glow
                    o.width = rich ? 2.2 + CGFloat(tier) * 1.3 : 2.6
                    ovs.append(o)
                }
            }
            v.addOverlays(ovs, level: .aboveRoads)
            routeOverlays[r.id] = (sig, ovs)
            var cum: [Double] = [0]
            for i in 1..<max(1, r.path.count) { cum.append(cum[i - 1] + Geo.distanceKm(r.path[i - 1], r.path[i])) }
            routeGeo[r.id] = (r.path, cum)
            if vehicles[r.id] == nil {
                let a = GameAnnotation(kind: .vehicle(routeID: r.id), coordinate: (r.path.first ?? GeoPoint(lat: 0, lon: 0)).coordinate,
                                       symbol: r.mode.symbol, tint: color, size: 24)
                vehicles[r.id] = a
                v.addAnnotation(a)
            } else {
                vehicles[r.id]?.tint = color
                if let a = vehicles[r.id], let view = v.view(for: a) as? GlassMarkerView { view.configure() }
            }
        }

        // 国家标记：已进入的国家显示渗透环，颜色随警觉变化
        let progressStep = controller?.energyMode == .smooth ? 0.005 : 0.02
        var want: [String: (Double, UIColor, String)] = [:]
        for (i, cs) in e.state.countries.enumerated() where cs.penetration > 0.02 || e.world.countries[i].id == selected {
            let d = e.world.countries[i]
            guard d.id != e.state.hq else { continue }
            let color = Self.alertColor(cs.alert)
            let symbol = e.isBranch(d.id) ? "building.2.fill" : (cs.alert >= 60 ? "exclamationmark" : "shippingbox.fill")
            want[d.id] = (cs.penetration, color, symbol)
        }
        for (id, a) in countryMarks where want[id] == nil { v.removeAnnotation(a); countryMarks[id] = nil }
        // 1.21 新界面：渗透最高的几个国家一直显示国名和进度（流畅 12 个、均衡 8 个、省电 5 个，省电和均衡按 5% 一档）
        let mode = controller?.energyMode ?? .balanced
        var labeled = Set<String>()
        if UIStyle.mapFirst {
            let n = mode == .smooth ? 12 : mode == .balanced ? 8 : 5
            labeled = Set(want.filter { $0.value.0 >= 0.05 }.sorted { $0.value.0 > $1.value.0 }.prefix(n).map(\.key))
        }
        for (id, w) in want {
            guard let d = e.world.country(id) else { continue }
            let pct = mode == .smooth ? Int(w.0 * 100) : Int(w.0 * 20) * 5
            let label = id == selected ? "\(LD(d.name)) \(Int(w.0 * 100))%" : (labeled.contains(id) ? "\(LD(d.name)) \(pct)%" : nil)
            if let a = countryMarks[id] {
                // 1.20.1：进度环变化不到 2%（流畅 0.5%）不重画，以前几乎每天都把一圈国家标记重画一遍
                let changed = a.tint != w.1 || a.symbol != w.2 || abs((a.progress ?? 0) - w.0) > progressStep || a.label != label
                if changed {
                    a.tint = w.1; a.symbol = w.2; a.progress = w.0; a.label = label
                    if let view = v.view(for: a) as? GlassMarkerView { view.configure() }
                }
            } else {
                let a = GameAnnotation(kind: .country(id), coordinate: d.labelPoint.coordinate, symbol: w.2, tint: w.1,
                                       label: label, progress: w.0, size: 26)
                countryMarks[id] = a
                v.addAnnotation(a)
            }
        }

        // 机会气泡
        let bids = Set(e.state.bubbles.map(\.id))
        for (id, a) in bubbles where !bids.contains(id) { v.removeAnnotation(a); bubbles[id] = nil }
        for b in e.state.bubbles where bubbles[b.id] == nil {
            let a = GameAnnotation(kind: .bubble(b.id), coordinate: b.point.coordinate, symbol: b.reward > 1 ? "sparkles" : "sparkle",
                                   tint: GamePalette.amber, size: 30)
            bubbles[b.id] = a
            v.addAnnotation(a)
        }

        // 总部、安全屋、灯塔：只有真的变了才换，免得每天把玻璃标记拆了重建
        // 1.20.1：总部的进度环每 5% 才算变了；排队数也不再算进来（海关标记按自己的内容换）
        let hqPen = Int((e.cstate(e.state.hq)?.penetration ?? 0) * 20)
        let houseIDs: [String] = e.state.safehouses.map { String($0.id) }
        let facIDs: [String] = e.facilities.map { String($0.id) }
        let rivalKeys: [String] = e.rivalsAlive.map { $0.id + $0.relation.rawValue + (selected == $0.hq ? "*" : "") }
        let curHouse: Int = e.state.agent.houseID ?? -1
        var agentKey = "\(e.state.hq)|\(hqPen)|\(selected == e.state.hq)|\(e.state.agent.location)|"
        agentKey += houseIDs.joined(separator: ",")
        agentKey += "|\(curHouse)|"
        agentKey += facIDs.joined(separator: ",")
        agentKey += "|"
        agentKey += rivalKeys.joined(separator: ",")
        agentKey += "|" + e.ex.wars.map(\.country).joined(separator: ",") + "|\(e.ex.alienContact)"
        agentKey += "|" + e.mapFlowSig(rich: false) + "|" + e.baseMapSig + "|" + (Self.beaconLabel(e) ?? "")
        if agentKey != agentSig {
            agentSig = agentKey
            rebuildAgentMarks(e, selected: selected)
        }

        rebuildDistribution(e)
        // 船不动时，有新航线才顺手把船放到现在的位置（地图每秒都会核对一次，不能每次都挪）
        if !ShipMotion.moving(controller?.energyMode ?? .balanced), vehicles.count != staticVehicleCount {
            staticVehicleCount = vehicles.count
            moveVehicles(e)
        }

        // 包围圈
        rebuildRing(e)
        Self.markCount = v.annotations.count
        Self.overlayCount = v.overlays.count
    }

    /// 建筑标记的颜色（和城市标签一致）
    static func buildingTint(_ symbol: String) -> UIColor {
        switch symbol {
        case "house.fill": return GamePalette.purple
        case "building.fill": return GamePalette.coral
        case "ferry.fill": return GamePalette.sky
        case "building.2.fill": return GamePalette.mint
        default: return GamePalette.amber
        }
    }

    private func rebuildAgentMarks(_ e: GameEngine, selected: String?) {
        guard let v = map else { return }
        var fresh: [GameAnnotation] = []
        if let hq = e.world.country(e.state.hq) {
            let pen = e.cstate(hq.id)?.penetration ?? 0
            fresh.append(GameAnnotation(kind: .hq, coordinate: hq.labelPoint.coordinate, symbol: "star.fill", tint: GamePalette.mint,
                                             label: selected == hq.id ? LS("{0} 总部", hq.name) : nil, progress: pen, size: 32))
        }
        // 对手总部（旁观和商战时一眼看到谁在哪）
        let rivalTints = [GamePalette.coral, GamePalette.sky, GamePalette.amber, GamePalette.purple,
                          UIColor(red: 0.6, green: 0.9, blue: 0.4, alpha: 1), UIColor.systemPink]
        for r in e.rivalsAlive {
            guard let d = e.world.country(r.hq) else { continue }
            let p = GeoPoint(lat: d.labelPoint.lat + 1.6, lon: d.labelPoint.lon - 1.6)
            fresh.append(GameAnnotation(kind: .safehouse(r.hq), coordinate: p.coordinate, symbol: "flag.2.crossed.fill",
                                             tint: rivalTints[r.color % rivalTints.count], label: selected == r.hq ? r.short : nil, size: 26))
        }
        // 1.10：每样设施各画一个标记，用它自己的图标和颜色；老存档里叠在一起的错开一点
        var spots: [String: Int] = [:]
        for f in e.facilities {
            let d = e.cfg.business.facility(f.kind)
            let key = "\(Int(f.point.lat * 200))|\(Int(f.point.lon * 200))"
            let k = spots[key, default: 0]
            spots[key] = k + 1
            var p = f.point
            if k > 0 {
                let ang = Double(k) * 1.9, km = 2.5 + Double(k) * 1.2
                p = GeoPoint(lat: p.lat + km / 111 * sin(ang), lon: p.lon + km / (111 * max(0.2, cos(p.lat * .pi / 180))) * cos(ang))
            }
            fresh.append(GameAnnotation(kind: .facility(f.id), coordinate: p.coordinate, symbol: d?.symbol ?? "shippingbox.fill",
                                             tint: Self.buildingTint(d?.symbol ?? ""), size: 22))
        }
        // 1.11：海关排队点，堵了变红
        for p in e.customsPoints.prefix(12) {
            fresh.append(GameAnnotation(kind: .customs(p.country), coordinate: p.point.coordinate, symbol: p.jammed ? "exclamationmark.triangle.fill" : "building.columns.fill",
                                             tint: p.jammed ? GamePalette.coral : GamePalette.purple,
                                             label: p.jammed ? LS("海关堵了") : (selected == p.country ? LS("海关排队") : nil), size: 24))
        }
        // 安全屋画在所在城市的街区上
        // 1.12：基地（金色，带等级），AI 商会的基地用它们自己的颜色
        let baseHouses = Set(e.bases.map(\.houseID))
        for b in e.bases {
            let p = GeoPoint(lat: b.point.lat + 0.012, lon: b.point.lon + 0.016)
            fresh.append(GameAnnotation(kind: .base(b.id), coordinate: p.coordinate, symbol: b.boss == nil ? "house.lodge" : "house.lodge.fill",
                                             tint: GamePalette.amber, label: selected == b.country ? LS("{0}基地 {1} 级", b.city, b.level) : LS("{0} 级", b.level), size: 26 + CGFloat(b.level) * 2))
        }
        for rb in e.rivalBases {
            guard let r = e.rival(rb.rival) else { continue }
            let p = GeoPoint(lat: rb.point.lat - 0.012, lon: rb.point.lon - 0.016)
            fresh.append(GameAnnotation(kind: .rivalBase(rb.id), coordinate: p.coordinate, symbol: "shield.lefthalf.filled",
                                             tint: rivalTints[r.color % rivalTints.count], label: selected == rb.country ? LS("{0} {1} 级", r.short, rb.level) : nil, size: 24))
        }
        for h in e.state.safehouses where h.id != e.state.agent.houseID && !baseHouses.contains(h.id) {
            let p: GeoPoint
            if let hp = h.point { p = hp }
            else if let d = e.world.country(h.country) { p = GeoPoint(lat: d.labelPoint.lat - 1.4, lon: d.labelPoint.lon + 1.4) }
            else { continue }
            fresh.append(GameAnnotation(kind: .house(h.id), coordinate: p.coordinate, symbol: "house.fill", tint: GamePalette.purple, size: 24))
        }
        // 战区：在国家中心画一团火
        for z in e.ex.wars {
            guard let d = e.world.country(z.country) else { continue }
            fresh.append(GameAnnotation(kind: .safehouse(z.country), coordinate: d.labelPoint.coordinate, symbol: "flame.fill",
                                             tint: GamePalette.coral, label: selected == z.country ? z.title : nil, size: 28))
        }
        // 外星站：收到信号以后才出现在南太平洋
        if e.ex.alienContact {
            fresh.append(GameAnnotation(kind: .station, coordinate: e.alienPoint.coordinate, symbol: "sparkles",
                                             tint: GamePalette.mint, label: e.exDef.alien.stationName, size: 30))
        }
        // 1.9：国家的旗帜
        if let n = e.myNation {
            fresh.append(GameAnnotation(kind: .safehouse(n.host), coordinate: n.capital.coordinate, symbol: "flag.fill",
                                             tint: GamePalette.mint, label: LD(n.name), size: 30))
        }
        for rn in e.rivalNations {
            fresh.append(GameAnnotation(kind: .safehouse(rn.host), coordinate: rn.capital.coordinate, symbol: "flag.fill",
                                             tint: rivalTints[rn.color % rivalTints.count], label: selected == rn.host ? LD(rn.name) : nil, size: 26))
        }
        fresh.append(GameAnnotation(kind: .beacon, coordinate: e.agentPoint.coordinate, symbol: "light.beacon.max.fill", tint: GamePalette.amber,
                                    label: Self.beaconLabel(e), size: 34))
        // 1.20.1：只换真的变了的标记（以前每次都整批拆掉再放回去，灯塔还会重新呼吸一遍）
        var next: [String: GameAnnotation] = [:]
        var add: [GameAnnotation] = []
        for a in fresh {
            let k = Self.markKey(a)
            guard next[k] == nil else { continue }
            if let old = agentMarkByKey[k] { next[k] = old } else { next[k] = a; add.append(a) }
        }
        let gone = agentMarkByKey.filter { next[$0.key] == nil }.map(\.value)
        if !gone.isEmpty { v.removeAnnotations(gone) }
        if !add.isEmpty { v.addAnnotations(add) }
        agentMarkByKey = next
        agentMarks = Array(next.values)
    }

    /// 1.21 新界面：灯塔的状态直接写在地图上的灯塔旁边（代号、身份、包围圈倒计时）
    static func beaconLabel(_ e: GameEngine) -> String? {
        guard UIStyle.mapFirst else { return nil }
        var s = LD(e.protagonist.codename) + " · " + LD(e.identityDef?.name ?? LS("身份已暴露"))
        if let d = e.daysUntilCaptured { s += " · " + LS("包围圈 {0} 天", d) }
        return s
    }

    /// 标记的内容：种类、位置、图标、颜色、文字、大小、进度（按 5%）
    private static func markKey(_ a: GameAnnotation) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, al: CGFloat = 0
        a.tint.getRed(&r, green: &g, blue: &b, alpha: &al)
        let c = a.coordinate
        return "\(a.kind)|\(Int(c.latitude * 10000))|\(Int(c.longitude * 10000))|\(a.symbol)|\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255))|\(a.label ?? "")|\(Int(a.size))|\(a.progress.map { Int($0 * 20) } ?? -1)"
    }

    /// 1.11：国内分销线。1.20.1：只有据点所在的国家、城市变了才重画
    private func rebuildDistribution(_ e: GameEngine) {
        guard let v = map else { return }
        let distCap = controller?.energyMode == .smooth ? 200 : (controller?.energyMode == .saver ? 15 : 40)
        let countries = Set(e.facilities.map(\.country)).union(e.state.safehouses.map(\.country)).sorted()
        var sig = "\(distCap)|"
        for c in countries { sig += c + ":" + e.myCities(in: c).joined(separator: "+") + ";" }
        guard sig != distSig else { return }
        distSig = sig
        v.removeOverlays(distOverlays)
        distOverlays.removeAll()
        for c in countries {
            for l in e.distributionLines(c) where distOverlays.count < distCap {
                var pts = [l.from.coordinate, l.to.coordinate]
                distOverlays.append(DistributionOverlay(coordinates: &pts, count: 2))
            }
        }
        v.addOverlays(distOverlays, level: .aboveRoads)
    }

    /// 领土：自己的国家用薄荷绿，AI 商会的国家用它们的颜色
    private func rebuildTerritory(_ e: GameEngine) {
        guard let v = map else { return }
        let rivalTints = [GamePalette.coral, GamePalette.sky, GamePalette.amber, GamePalette.purple,
                          UIColor(red: 0.6, green: 0.9, blue: 0.4, alpha: 1), UIColor.systemPink]
        var want: [(GeoPoint, Double, UIColor, Bool)] = []
        if let n = e.myNation { want.append((n.capital, n.radiusKm, GamePalette.mint, true)) }
        for rn in e.rivalNations { want.append((rn.capital, rn.radiusKm, rivalTints[rn.color % rivalTints.count], false)) }
        // 1.20.1：领土半径每变 25 公里才重画（以前变 1 公里就整圈重画）
        let sig = want.map { "\(Int($0.0.lat * 10)),\(Int($0.0.lon * 10)),\(Int($0.1 / 25)),\($0.3)" }.joined(separator: "|")
        guard sig != territorySig else { return }
        territorySig = sig
        if !territories.isEmpty { v.removeOverlays(territories); territories = [] }
        for w in want {
            let o = TerritoryOverlay(center: w.0.coordinate, radius: w.1 * 1000)
            o.color = w.2
            o.mine = w.3
            territories.append(o)
        }
        if !territories.isEmpty { v.addOverlays(territories, level: .aboveRoads) }
    }

    private func rebuildRing(_ e: GameEngine) {
        rebuildTerritory(e)
        guard let v = map else { return }
        let wantRing = e.state.agent.huntLevel >= 2 ? e.state.agent.huntCenter : nil
        let sig = wantRing.map { "\(Int($0.lat * 5))-\(Int($0.lon * 5))-\(Int(e.state.agent.huntRadius / 50))" } ?? ""
        if sig != ringSig {
            ringSig = sig
            if let r = ring { v.removeOverlay(r); ring = nil }
            if let c = wantRing {
                let r = HuntRingOverlay(center: c.coordinate, radius: max(80, e.state.agent.huntRadius) * 1000)
                ring = r
                v.addOverlay(r, level: .aboveLabels)
            }
        }
    }

    private func moveVehicles(_ e: GameEngine) {
        guard let v = map else { return }
        // 只挪屏幕里（加一圈余量）的船和飞机；屏幕外的等进入视野再说
        let vis = v.visibleMapRect.insetBy(dx: -v.visibleMapRect.width * 0.25, dy: -v.visibleMapRect.height * 0.25)
        let wholeWorld = vis.width >= MKMapRect.world.width * 0.9
        for r in e.state.routes {
            guard let a = vehicles[r.id], let g = routeGeo[r.id], let total = g.cumulative.last, total > 0, g.points.count > 1 else { continue }
            let target = r.position * total
            var lo = 0, hi = g.cumulative.count - 1
            while lo < hi - 1 {
                let mid = (lo + hi) / 2
                if g.cumulative[mid] < target { lo = mid } else { hi = mid }
            }
            let seg = max(1e-6, g.cumulative[hi] - g.cumulative[lo])
            let t = max(0, min(1, (target - g.cumulative[lo]) / seg))
            let p0 = g.points[lo], p1 = g.points[hi]
            var dlon = p1.lon - p0.lon
            if dlon > 180 { dlon -= 360 } else if dlon < -180 { dlon += 360 }
            var lon = p0.lon + dlon * t
            if lon > 180 { lon -= 360 } else if lon < -180 { lon += 360 }
            let c = CLLocationCoordinate2D(latitude: p0.lat + (p1.lat - p0.lat) * t, longitude: lon)
            if !wholeWorld && !vis.contains(MKMapPoint(c)) && !vis.contains(MKMapPoint(a.coordinate)) { continue }
            // 动得太少（不到约 50 米）就不动，省掉一次重画
            if abs(c.latitude - a.coordinate.latitude) < 0.0005 && abs(c.longitude - a.coordinate.longitude) < 0.0005 { continue }
            a.coordinate = c
            PerfProbe.count(.vehicleMove)
        }
    }

    // MARK: 画线

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let o = overlay as? RouteOverlay {
            let r = MKPolylineRenderer(polyline: o)
            r.lineCap = .round
            r.lineJoin = .round
            if o.glow {
                r.strokeColor = o.color.withAlphaComponent(0.22)
                r.lineWidth = o.width * 3.2
            } else {
                r.strokeColor = o.color.withAlphaComponent(0.9)
                r.lineWidth = o.width
                if o.dashed { r.lineDashPattern = [6, 5] }
            }
            return r
        }
        if let d = overlay as? DistributionOverlay {
            let r = MKPolylineRenderer(polyline: d)
            r.strokeColor = GamePalette.amber.withAlphaComponent(0.85)
            r.lineWidth = 1.6
            r.lineCap = .round
            r.lineDashPattern = [2, 5]
            return r
        }
        if let t = overlay as? TerritoryOverlay {
            let r = MKCircleRenderer(circle: t)
            r.strokeColor = t.color.withAlphaComponent(0.95)
            r.fillColor = t.color.withAlphaComponent(t.mine ? 0.16 : 0.11)
            r.lineWidth = t.mine ? 2.5 : 1.8
            // 1.20.1：圆圈上的虚线是地图最费 CPU 的一项（每块地图瓦片都要把整圈切成几千段），只在流畅档画虚线
            if !t.mine && Self.dashedCircles { r.lineDashPattern = [4, 4] }
            if !t.mine && !Self.dashedCircles { r.strokeColor = t.color.withAlphaComponent(0.6) }
            return r
        }
        if let c = overlay as? HuntRingOverlay {
            let r = MKCircleRenderer(circle: c)
            r.strokeColor = GamePalette.coral.withAlphaComponent(0.9)
            r.fillColor = GamePalette.coral.withAlphaComponent(0.08)
            r.lineWidth = 2
            if Self.dashedCircles { r.lineDashPattern = [8, 6] }
            return r
        }
        return MKOverlayRenderer(overlay: overlay)
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if annotation is PlaceAnnotation {
            let v = mapView.dequeueReusableAnnotationView(withIdentifier: PlaceMarkerView.reuseID, for: annotation)
            (v as? PlaceMarkerView)?.configure()
            return v
        }
        guard annotation is GameAnnotation else { return nil }
        let v = mapView.dequeueReusableAnnotationView(withIdentifier: GlassMarkerView.reuseID, for: annotation)
        (v as? GlassMarkerView)?.configure()
        return v
    }

    // MARK: 工具

    static func alertColor(_ alert: Double) -> UIColor {
        if alert >= 60 { return GamePalette.coral }
        if alert >= 30 { return GamePalette.amber }
        return GamePalette.mint
    }

    /// 跨过 180° 经线的路径拆成几段，免得横穿整张地图
    /// 1.20：点太多的航线隔几个取一个（首尾保留），画起来省很多
    static func thinned(_ pts: [GeoPoint], max n: Int) -> [GeoPoint] {
        guard pts.count > n, n > 2 else { return pts }
        let step = Double(pts.count - 1) / Double(n - 1)
        var out: [GeoPoint] = []
        out.reserveCapacity(n)
        for i in 0..<n { out.append(pts[min(pts.count - 1, Int((Double(i) * step).rounded()))]) }
        return out
    }

    static func splitAtAntimeridian(_ pts: [GeoPoint]) -> [[CLLocationCoordinate2D]] {
        var out: [[CLLocationCoordinate2D]] = []
        var cur: [CLLocationCoordinate2D] = []
        for (i, p) in pts.enumerated() {
            if i > 0 {
                let q = pts[i - 1]
                if abs(p.lon - q.lon) > 180 {
                    // 在经线处插一个点
                    let east = q.lon > 0
                    let qLon = q.lon, pLon = p.lon + (east ? 360 : -360)
                    let edge = east ? 180.0 : -180.0
                    let t = (edge - qLon) / (pLon - qLon)
                    let lat = q.lat + (p.lat - q.lat) * t
                    cur.append(CLLocationCoordinate2D(latitude: lat, longitude: edge))
                    out.append(cur)
                    cur = [CLLocationCoordinate2D(latitude: lat, longitude: -edge)]
                }
            }
            cur.append(p.coordinate)
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

private final class SatelliteLinkProxy: NSObject {
    weak var target: SatelliteMapCoordinator?
    init(_ t: SatelliteMapCoordinator) { target = t }
    @MainActor @objc func tick(_ l: CADisplayLink) { target?.step() }
}

extension GeoPoint {
    /// 1.13：坏坐标（不是数、超出范围）一律拉回到合法范围，免得地图收到坏点直接退出
    var coordinate: CLLocationCoordinate2D {
        let la = lat.isFinite ? min(89.9, max(-89.9, lat)) : 0
        var lo = lon.isFinite ? lon : 0
        if lo > 180 || lo < -180 { lo = (lo + 180).truncatingRemainder(dividingBy: 360); if lo < 0 { lo += 360 }; lo -= 180 }
        return CLLocationCoordinate2D(latitude: la, longitude: lo)
    }
}

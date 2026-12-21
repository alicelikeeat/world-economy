import SwiftUI
import SceneKit
import UIKit
import simd

// MARK: - 3D 地球（SceneKit）
// 底图：NASA 蓝色弹珠卫星图（没有时用程序生成的备用图）。
// 上面一层半透明球面画各国渗透和警觉，再上面是航线、船、飞机和机会气泡。

struct GlobeView: UIViewRepresentable {
    @ObservedObject var controller: GameController
    var interactive = true

    func makeCoordinator() -> GlobeCoordinator { GlobeCoordinator(controller: controller, interactive: interactive) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        let mode = controller.energyMode
        v.antialiasingMode = mode == .smooth ? .multisampling4X : (mode == .balanced ? .multisampling2X : .none)
        v.preferredFramesPerSecond = interactive ? mode.globeFPS : min(30, mode.globeFPS)
        v.rendersContinuously = !interactive || controller.advancing
        v.scene = context.coordinator.scene
        v.pointOfView = context.coordinator.cameraNode
        context.coordinator.attach(v)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.sync()
    }

    static func dismantleUIView(_ v: SCNView, coordinator: GlobeCoordinator) {
        coordinator.detach()
    }
}

@MainActor
final class GlobeCoordinator: NSObject, UIGestureRecognizerDelegate {
    weak var controller: GameController?
    let interactive: Bool
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let globe = SCNNode()
    private let overlay = SCNNode()
    private let routesNode = SCNNode()
    private let vehiclesNode = SCNNode()
    private var lastStaticMove: CFTimeInterval = 0
    private let bubblesNode = SCNNode()
    private let markersNode = SCNNode()
    private weak var view: SCNView?
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var energy: EnergyMode?

    // 相机
    private var camLat: Double = 22
    private var camLon: Double = 105
    private var camDist: Double = 2.9
    private var velLat: Double = 0
    private var velLon: Double = 0
    private var focusTarget: GeoPoint?
    private var userTouching = false

    // 缓存
    private var lastStructure = -1
    private var lastSelected: String?
    private var lastHQ: String?
    private var routeCache: [Int: RouteGeom] = [:]
    private var vehicleNodes: [Int: SCNNode] = [:]
    private var bubbleNodes: [Int: SCNNode] = [:]
    private let overlayMap: OverlayMap

    struct RouteGeom {
        var signature: String
        var points: [SIMD3<Float>]
        var cumulative: [Float]
        var node: SCNNode
    }

    init(controller: GameController, interactive: Bool) {
        self.controller = controller
        self.interactive = interactive
        self.overlayMap = OverlayMap.shared
        super.init()
        buildScene()
    }

    // MARK: 场景

    private func buildScene() {
        let cam = SCNCamera()
        cam.fieldOfView = 40
        cam.zNear = 0.05
        cam.zFar = 50
        cameraNode.camera = cam
        scene.rootNode.addChildNode(cameraNode)

        // 光：一盏跟着相机的主光 + 环境光，让看到的这一面亮着，像谷歌地球
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.light?.color = UIColor(white: 1, alpha: 1)
        key.eulerAngles = SCNVector3(-0.35, 0.45, 0)
        cameraNode.addChildNode(key)
        let amb = SCNNode()
        amb.light = SCNLight()
        amb.light?.type = .ambient
        amb.light?.intensity = 420
        amb.light?.color = UIColor(red: 0.7, green: 0.78, blue: 0.95, alpha: 1)
        scene.rootNode.addChildNode(amb)

        // 地球
        let g = GlobeMesh.sphere(radius: 1, rows: 96, cols: 192)
        let m = SCNMaterial()
        m.diffuse.contents = GlobeTextures.day()
        m.diffuse.mipFilter = .linear
        m.diffuse.wrapS = .repeat
        m.specular.contents = UIColor(white: 0.12, alpha: 1)
        m.shininess = 0.2
        m.lightingModel = .lambert
        m.isDoubleSided = false
        g.materials = [m]
        globe.geometry = g
        globe.name = "globe"
        scene.rootNode.addChildNode(globe)

        // 国家图层
        let og = GlobeMesh.sphere(radius: 1.0025, rows: 72, cols: 144)
        let om = SCNMaterial()
        // 和地球一起受光，颜色像一层薄玻璃罩在卫星图上，而不是发光的色块
        om.lightingModel = .lambert
        om.diffuse.contents = overlayMap.image(colors: [:], borders: true)
        om.diffuse.magnificationFilter = .linear
        om.diffuse.minificationFilter = .linear
        om.diffuse.mipFilter = .linear
        om.writesToDepthBuffer = false
        om.isDoubleSided = false
        og.materials = [om]
        overlay.geometry = og
        overlay.renderingOrder = 1
        overlay.name = "overlay"
        scene.rootNode.addChildNode(overlay)

        // 大气光晕
        let halo = SCNNode(geometry: SCNPlane(width: 2.9, height: 2.9))
        let hm = SCNMaterial()
        hm.lightingModel = .constant
        hm.diffuse.contents = GlobeTextures.halo()
        hm.writesToDepthBuffer = false
        hm.readsFromDepthBuffer = false
        halo.geometry?.materials = [hm]
        halo.renderingOrder = -10
        halo.constraints = [SCNBillboardConstraint()]
        halo.name = "halo"
        scene.rootNode.addChildNode(halo)

        for n in [routesNode, vehiclesNode, bubblesNode, markersNode] { scene.rootNode.addChildNode(n) }
        routesNode.renderingOrder = 2
        updateCamera()
    }

    func attach(_ v: SCNView) {
        view = v
        if interactive {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(onPinch(_:)))
            pinch.delegate = self
            let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
            v.addGestureRecognizer(pan)
            v.addGestureRecognizer(pinch)
            v.addGestureRecognizer(tap)
        } else {
            v.isUserInteractionEnabled = false
            camDist = 2.6
        }
        lastTime = CACurrentMediaTime()
        let l = CADisplayLink(target: GlobeLinkProxy(self), selector: #selector(GlobeLinkProxy.tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        sync()
    }

    func detach() {
        link?.invalidate()
        link = nil
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // MARK: 手势

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        guard let v = view else { return }
        let t = g.translation(in: v)
        g.setTranslation(.zero, in: v)
        let k = 0.16 * (camDist - 0.95)
        camLon -= Double(t.x) * k
        camLat = max(-80, min(80, camLat + Double(t.y) * k))
        focusTarget = nil
        switch g.state {
        case .began, .changed:
            userTouching = true
            velLat = 0; velLon = 0
        default:
            userTouching = false
            let vel = g.velocity(in: v)
            velLon = -Double(vel.x) * k * 0.9
            velLat = Double(vel.y) * k * 0.9
        }
        updateCamera()
    }

    @objc private func onPinch(_ g: UIPinchGestureRecognizer) {
        camDist = max(1.28, min(4.2, camDist / Double(g.scale)))
        g.scale = 1
        updateCamera()
    }

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        guard let v = view, let c = controller else { return }
        let p = g.location(in: v)
        let hits = v.hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true])
        if let b = hits.first(where: { ($0.node.name ?? "").hasPrefix("bubble-") }),
           let id = Int((b.node.name ?? "").dropFirst("bubble-".count)) {
            c.collect(bubble: id)
            return
        }
        // 1.9：点在航线附近就弹出航线面板
        if let rid = routeNear(p, in: v) {
            c.selectedRoute = c.selectedRoute == rid ? nil : rid
            return
        }
        c.selectedRoute = nil
        guard let h = hits.first(where: { $0.node.name == "globe" }) else {
            c.selectedCountry = nil
            return
        }
        let uv = h.textureCoordinates(withMappingChannel: 0)
        let geo = GeoPoint(lat: 90 - Double(uv.y) * 180, lon: Double(uv.x) * 360 - 180)
        let country = c.world.countryAt(geo)?.id
        c.selectedCountry = (country == c.selectedCountry) ? nil : country
    }

    // MARK: 每帧

    fileprivate func step(_ t: CFTimeInterval) {
        let dt = min(0.1, t - lastTime)
        lastTime = t
        if !interactive {
            camLon += dt * 6
            updateCamera()
        } else if let f = focusTarget {
            var dlon = f.lon - camLon
            while dlon > 180 { dlon -= 360 }
            while dlon < -180 { dlon += 360 }
            let dlat = f.lat - camLat
            let k = min(1, dt * 4)
            camLon += dlon * k
            camLat += dlat * k
            if abs(dlon) < 0.2 && abs(dlat) < 0.2 { focusTarget = nil }
            updateCamera()
        } else if !userTouching && (abs(velLat) > 0.01 || abs(velLon) > 0.01) {
            camLon += velLon * dt
            camLat = max(-80, min(80, camLat + velLat * dt))
            let decay = exp(-dt * 3.5)
            velLat *= decay; velLon *= decay
            updateCamera()
        }
        // 1.20.1：船不动时（省电档默认）每 20 秒才挪一次
        if let c = controller, let e = c.engine, ShipMotion.moving(c.energyMode) || t - lastStaticMove > 20 {
            lastStaticMove = t
            moveVehicles(e)
        }
    }

    private func updateCamera() {
        let p = Geo.vector(GeoPoint(lat: camLat, lon: camLon), radius: camDist)
        cameraNode.simdPosition = p
        cameraNode.look(at: SCNVector3Zero, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
    }

    func focus(on p: GeoPoint) { focusTarget = p; velLat = 0; velLon = 0 }

    // MARK: 同步游戏状态

    func sync() {
        guard let c = controller else { return }
        link?.isPaused = c.suspended
        // 1.20：时间停着、没人拖地球时不再一直重画；船在动、相机在转时 SceneKit 会自己重画
        // 1.20.1：船不动时，时间在走也不用一直重画
        let live = !c.suspended && ((c.advancing && ShipMotion.moving(c.energyMode)) || !interactive)
        if interactive { HeatRecorder.mapKind = "globe" }
        view?.rendersContinuously = live
        view?.isPlaying = live
        let mode = c.energyMode
        if mode != energy {
            energy = mode
            // 主菜单后面转的那颗地球不用太高帧率
            let fps = interactive ? mode.globeFPS : min(30, mode.globeFPS)
            view?.preferredFramesPerSecond = fps
            view?.antialiasingMode = mode == .smooth ? .multisampling4X : (mode == .balanced ? .multisampling2X : .none)
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: Float(min(15, fps)), maximum: Float(fps), preferred: Float(fps))
        }
        guard let e = c.engine else {
            if lastStructure != -2 {
                lastStructure = -2
                clearGame()
            }
            return
        }
        if c.structureVersion != lastStructure || c.selectedCountry != lastSelected || e.state.hq != lastHQ {
            if c.selectedCountry != lastSelected, let sel = c.selectedCountry, let d = c.world.country(sel), interactive {
                focus(on: d.labelPoint)
            }
            lastStructure = c.structureVersion
            lastSelected = c.selectedCountry
            lastHQ = e.state.hq
            rebuild(e, selected: c.selectedCountry)
        }
    }

    private func clearGame() {
        for n in routesNode.childNodes + vehiclesNode.childNodes + bubblesNode.childNodes + markersNode.childNodes { n.removeFromParentNode() }
        routeCache.removeAll(); vehicleNodes.removeAll(); bubbleNodes.removeAll()
        overlay.geometry?.firstMaterial?.diffuse.contents = overlayMap.image(colors: [:], borders: true)
    }

    private func rebuild(_ e: GameEngine, selected: String?) {
        // 国家颜色
        var colors: [Int: SIMD4<Float>] = [:]
        let mint = SIMD3<Float>(0.37, 0.95, 0.76), coral = SIMD3<Float>(1.0, 0.42, 0.36), amber = SIMD3<Float>(1.0, 0.82, 0.4)
        for (i, cs) in e.state.countries.enumerated() {
            let d = e.world.countries[i]
            let pen = Float(cs.penetration), alert = Float(cs.alert / 100)
            var rgb = mint
            var a: Float = 0
            if pen > 0.001 {
                a = 0.07 + 0.17 * min(1, pen / 0.6)
                if alert > 0.2 {
                    let k = min(1, (alert - 0.2) / 0.6)
                    rgb = k < 0.5 ? simd_mix(mint, amber, SIMD3(repeating: k * 2)) : simd_mix(amber, coral, SIMD3(repeating: (k - 0.5) * 2))
                    a = max(a, 0.10 + 0.15 * k)
                }
            } else if alert > 0.3 {
                rgb = coral; a = 0.10 * alert
            }
            if d.id == e.state.hq { rgb = mint; a = 0.3 }
            if let n = e.myNation, n.method == "proxy", d.id == n.host { rgb = mint; a = 0.38 }
            if d.id == selected { rgb = simd_mix(rgb, SIMD3(repeating: 1), SIMD3(repeating: 0.25)); a = min(0.36, max(a + 0.08, 0.2)) }
            if a > 0 { colors[d.index] = SIMD4(rgb, a) }
        }
        overlay.geometry?.firstMaterial?.diffuse.contents = overlayMap.image(colors: colors, borders: true)

        // 航线
        let ids = Set(e.state.routes.map(\.id))
        for (id, g) in routeCache where !ids.contains(id) {
            g.node.removeFromParentNode(); routeCache[id] = nil
            vehicleNodes[id]?.removeFromParentNode(); vehicleNodes[id] = nil
        }
        for r in e.state.routes {
            let sig = "\(r.path.count)-\(r.path.first?.lat ?? 0)-\(r.path.last?.lon ?? 0)-\(r.lengthKm)-\(r.smuggling)"
            if routeCache[r.id]?.signature == sig { continue }
            routeCache[r.id]?.node.removeFromParentNode()
            let geom = RouteBuilder.build(r)
            routesNode.addChildNode(geom.node)
            routeCache[r.id] = RouteGeom(signature: sig, points: geom.points, cumulative: geom.cumulative, node: geom.node)
            vehicleNodes[r.id]?.removeFromParentNode()
            let vn = RouteBuilder.vehicle(r)
            vehiclesNode.addChildNode(vn)
            vehicleNodes[r.id] = vn
        }

        // 机会气泡
        let bids = Set(e.state.bubbles.map(\.id))
        for (id, n) in bubbleNodes where !bids.contains(id) { n.removeFromParentNode(); bubbleNodes[id] = nil }
        for b in e.state.bubbles where bubbleNodes[b.id] == nil {
            let n = RouteBuilder.bubble(b)
            bubblesNode.addChildNode(n)
            bubbleNodes[b.id] = n
        }

        // 总部标记
        for n in markersNode.childNodes { n.removeFromParentNode() }
        if let hq = e.world.country(e.state.hq) {
            let p = hq.port?.point ?? hq.labelPoint
            markersNode.addChildNode(RouteBuilder.marker(symbol: "star.fill", color: UIColor(red: 0.37, green: 0.95, blue: 0.76, alpha: 1), at: p, size: 0.05))
        }
        for id in e.origins where id != e.state.hq {
            if let d = e.world.country(id) {
                markersNode.addChildNode(RouteBuilder.marker(symbol: "circle.fill", color: UIColor(red: 0.37, green: 0.95, blue: 0.76, alpha: 0.9), at: d.port?.point ?? d.labelPoint, size: 0.025))
            }
        }

        // 安全屋、灯塔的位置和追捕包围圈
        // 同一国家的几间安全屋在地球上太近，按国家只画一个
        var seen = Set<String>()
        for h in e.state.safehouses where h.country != e.state.agent.location && seen.insert(h.country).inserted {
            guard let d = e.world.country(h.country) else { continue }
            let p = GeoPoint(lat: d.labelPoint.lat - 1.2, lon: d.labelPoint.lon + 1.2)
            markersNode.addChildNode(RouteBuilder.marker(symbol: "house.fill", color: GamePalette.purple, at: p, size: 0.03))
        }
        for r in e.rivalsAlive {
            guard let d = e.world.country(r.hq) else { continue }
            let p = GeoPoint(lat: d.labelPoint.lat + 1.4, lon: d.labelPoint.lon - 1.4)
            markersNode.addChildNode(RouteBuilder.marker(symbol: "flag.2.crossed.fill", color: GamePalette.coral, at: p, size: 0.028))
        }
        // 战区和外星站
        for z in e.ex.wars {
            guard let d = e.world.country(z.country) else { continue }
            markersNode.addChildNode(RouteBuilder.marker(symbol: "flame.fill", color: GamePalette.coral, at: d.labelPoint, size: 0.034))
        }
        // 1.9：国家的旗帜
        if let n = e.myNation {
            markersNode.addChildNode(RouteBuilder.marker(symbol: "flag.fill", color: GamePalette.mint, at: n.capital, size: 0.045))
        }
        for rn in e.rivalNations {
            markersNode.addChildNode(RouteBuilder.marker(symbol: "flag.fill", color: GamePalette.coral, at: rn.capital, size: 0.034))
        }
        if e.ex.alienContact {
            markersNode.addChildNode(RouteBuilder.marker(symbol: "sparkles", color: GamePalette.mint, at: e.alienPoint, size: 0.04))
        }
        if let d = e.world.country(e.state.agent.location) {
            let p = GeoPoint(lat: d.labelPoint.lat - 1.2, lon: d.labelPoint.lon + 1.2)
            let beacon = RouteBuilder.marker(symbol: "light.beacon.max.fill", color: GamePalette.amber, at: p, size: 0.045)
            beacon.renderingOrder = 7
            let up = SCNAction.scale(to: 1.12, duration: 0.8)
            up.timingMode = .easeInEaseOut
            let down = SCNAction.scale(to: 0.94, duration: 0.8)
            down.timingMode = .easeInEaseOut
            beacon.runAction(.repeatForever(.sequence([up, down])))
            markersNode.addChildNode(beacon)
        }
        if e.state.agent.huntLevel >= 2, let c = e.state.agent.huntCenter {
            markersNode.addChildNode(RouteBuilder.ring(center: c, radiusKm: max(80, e.state.agent.huntRadius), color: GamePalette.coral))
        }
    }

    /// 离点击位置 22 点以内、朝向镜头那一面的航线
    private func routeNear(_ p: CGPoint, in v: SCNView) -> Int? {
        let cam = simd_normalize(v.pointOfView?.simdWorldPosition ?? SIMD3<Float>(0, 0, 3))
        var best: (id: Int, d: CGFloat)? = nil
        for (id, g) in routeCache {
            let step = max(1, g.points.count / 160)
            var prev: CGPoint? = nil
            var i = 0
            while i < g.points.count {
                let w = g.points[i]
                i += step
                guard simd_dot(simd_normalize(w), cam) > 0.15 else { prev = nil; continue }
                let q = v.projectPoint(SCNVector3(w.x, w.y, w.z))
                let pt = CGPoint(x: CGFloat(q.x), y: CGFloat(q.y))
                if let a = prev {
                    let d = Self.segmentDistance(p, a, pt)
                    if d < 22 && d < (best?.d ?? .infinity) { best = (id, d) }
                }
                prev = pt
            }
        }
        return best?.id
    }

    static func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0.01 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private func moveVehicles(_ e: GameEngine) {
        for r in e.state.routes {
            guard let g = routeCache[r.id], let n = vehicleNodes[r.id], let total = g.cumulative.last, total > 0 else { continue }
            let target = Float(r.position) * total
            var lo = 0, hi = g.cumulative.count - 1
            while lo < hi - 1 {
                let mid = (lo + hi) / 2
                if g.cumulative[mid] < target { lo = mid } else { hi = mid }
            }
            let seg = max(1e-6, g.cumulative[hi] - g.cumulative[lo])
            let t = (target - g.cumulative[lo]) / seg
            let p = simd_mix(g.points[lo], g.points[hi], SIMD3(repeating: max(0, min(1, t))))
            n.simdPosition = p * 1.004
        }
    }
}

private final class GlobeLinkProxy: NSObject {
    weak var owner: GlobeCoordinator?
    init(_ o: GlobeCoordinator) { owner = o }
    @objc func tick(_ l: CADisplayLink) {
        MainActor.assumeIsolated { owner?.step(l.targetTimestamp) }
    }
}

// MARK: - 球面网格（已知的经纬度 ↔ 贴图坐标对应关系）

enum GlobeMesh {
    static func sphere(radius: Float, rows: Int, cols: Int) -> SCNGeometry {
        var verts: [SCNVector3] = [], norms: [SCNVector3] = [], uvs: [CGPoint] = []
        verts.reserveCapacity((rows + 1) * (cols + 1))
        for i in 0...rows {
            let lat = 90 - Double(i) * 180 / Double(rows)
            for j in 0...cols {
                let lon = -180 + Double(j) * 360 / Double(cols)
                let n = Geo.vector(GeoPoint(lat: lat, lon: lon))
                verts.append(SCNVector3(n * radius))
                norms.append(SCNVector3(n))
                uvs.append(CGPoint(x: Double(j) / Double(cols), y: Double(i) / Double(rows)))
            }
        }
        var idx: [UInt32] = []
        idx.reserveCapacity(rows * cols * 6)
        let w = UInt32(cols + 1)
        for i in 0..<UInt32(rows) {
            for j in 0..<UInt32(cols) {
                let tl = i * w + j, tr = tl + 1, bl = tl + w, br = bl + 1
                idx += [tl, bl, tr, tr, bl, br]
            }
        }
        let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: norms), SCNGeometrySource(textureCoordinates: uvs)],
                              elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        return geo
    }
}

// MARK: - 贴图

enum GlobeTextures {
    static func day() -> UIImage {
        for name in ["globe_day", "globe_day_fallback"] {
            if let p = Bundle.main.path(forResource: name, ofType: "jpg"), let img = UIImage(contentsOfFile: p) { return img }
        }
        return UIImage()
    }

    static func halo() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cs = CGColorSpaceCreateDeviceRGB()
            let colors = [UIColor(red: 0.35, green: 0.7, blue: 1, alpha: 0).cgColor,
                          UIColor(red: 0.35, green: 0.7, blue: 1, alpha: 0.55).cgColor,
                          UIColor(red: 0.3, green: 0.55, blue: 1, alpha: 0.18).cgColor,
                          UIColor(red: 0.3, green: 0.5, blue: 1, alpha: 0).cgColor] as CFArray
            let locs: [CGFloat] = [0.66, 0.70, 0.78, 1.0]
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: locs) {
                let c = CGPoint(x: 128, y: 128)
                ctx.cgContext.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: 128, options: [])
            }
        }
    }

    static func symbol(_ name: String, color: UIColor, size: CGFloat = 96, background: Bool = true) -> UIImage {
        let s = CGSize(width: size, height: size)
        return UIGraphicsImageRenderer(size: s).image { _ in
            if background {
                // 玻璃珠：半透明深色底、径向高光、亮边和顶部反光
                let r = CGRect(origin: .zero, size: s).insetBy(dx: size * 0.06, dy: size * 0.06)
                let ctx = UIGraphicsGetCurrentContext()
                ctx?.saveGState()
                UIBezierPath(ovalIn: r).addClip()
                let cs = CGColorSpaceCreateDeviceRGB()
                let colors = [color.withAlphaComponent(0.45).cgColor, UIColor(red: 0.03, green: 0.07, blue: 0.15, alpha: 0.72).cgColor] as CFArray
                if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
                    ctx?.drawRadialGradient(grad, startCenter: CGPoint(x: r.midX, y: r.minY + r.height * 0.3), startRadius: 0,
                                            endCenter: CGPoint(x: r.midX, y: r.midY), endRadius: r.width * 0.62, options: [.drawsAfterEndLocation])
                }
                UIColor.white.withAlphaComponent(0.28).setFill()
                UIBezierPath(ovalIn: CGRect(x: r.minX + r.width * 0.2, y: r.minY + r.height * 0.05, width: r.width * 0.6, height: r.height * 0.32)).fill()
                ctx?.restoreGState()
                let p = UIBezierPath(ovalIn: r.insetBy(dx: size * 0.025, dy: size * 0.025))
                p.lineWidth = size * 0.045
                color.withAlphaComponent(0.85).setStroke()
                p.stroke()
                let hi = UIBezierPath(ovalIn: r.insetBy(dx: size * 0.06, dy: size * 0.06))
                hi.lineWidth = size * 0.015
                UIColor.white.withAlphaComponent(0.5).setStroke()
                hi.stroke()
            }
            let cfg = UIImage.SymbolConfiguration(pointSize: size * (background ? 0.42 : 0.7), weight: .bold)
            if let img = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) {
                let r = CGRect(x: (size - img.size.width) / 2, y: (size - img.size.height) / 2, width: img.size.width, height: img.size.height)
                img.draw(in: r)
            }
        }
    }
}

// MARK: - 国家图层贴图（CPU 生成，和国家编号图同样的分辨率）

final class OverlayMap {
    static let shared = OverlayMap(world: WorldData.shared)
    let w: Int, h: Int
    private let ids: [UInt8]
    private let border: [Bool]

    /// 直接用全分辨率国家编号图，边界更细、更平滑
    init(world: WorldData) {
        let w = world.idMapWidth, h = world.idMap.count / max(1, world.idMapWidth)
        let ids = world.idMap
        var b = [Bool](repeating: false, count: w * h)
        for y in 1..<(h - 1) {
            for x in 0..<w {
                let i = y * w + x
                let v = ids[i]
                if v == 0 { continue }
                let r = ids[y * w + (x + 1) % w], d = ids[i + w]
                if (r != v && r != 0) || (d != v && d != 0) { b[i] = true }
            }
        }
        self.w = w
        self.h = h
        self.ids = ids
        self.border = b
    }

    func image(colors: [Int: SIMD4<Float>], borders: Bool) -> CGImage? {
        var lut = [UInt32](repeating: 0, count: 256)
        func pack(_ c: SIMD4<Float>) -> UInt32 {
            let a = max(0, min(1, c.w))
            let r = UInt32(max(0, min(255, c.x * a * 255))), g = UInt32(max(0, min(255, c.y * a * 255))), b = UInt32(max(0, min(255, c.z * a * 255)))
            return r | (g << 8) | (b << 16) | (UInt32(a * 255) << 24)
        }
        var borderLut = [UInt32](repeating: 0, count: 256)
        for (k, c) in colors where k >= 0 && k < 256 {
            lut[k] = pack(c)
            // 有颜色的国家，边界是一条更亮的细线（像玻璃的高光边）
            let hi = simd_mix(SIMD3(c.x, c.y, c.z), SIMD3(repeating: 1), SIMD3(repeating: 0.35))
            borderLut[k] = pack(SIMD4(hi, min(0.85, c.w * 2.2)))
        }
        let borderColor = pack(SIMD4(1, 1, 1, 0.18))
        var px = [UInt32](repeating: 0, count: w * h)
        ids.withUnsafeBufferPointer { ip in
            border.withUnsafeBufferPointer { bp in
                px.withUnsafeMutableBufferPointer { out in
                    for i in 0..<(w * h) {
                        let c = lut[Int(ip[i])]
                        if borders && bp[i] {
                            out[i] = c == 0 ? borderColor : borderLut[Int(ip[i])]
                        } else {
                            out[i] = c
                        }
                    }
                }
            }
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

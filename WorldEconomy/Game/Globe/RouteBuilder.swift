import SceneKit
import UIKit
import simd

// MARK: - 航线、载具、气泡和标记的 3D 几何

enum GamePalette {
    static let mint = UIColor(red: 0.37, green: 0.95, blue: 0.76, alpha: 1)    // 你的货和收入
    static let amber = UIColor(red: 1.0, green: 0.82, blue: 0.40, alpha: 1)    // 预警和空运
    static let coral = UIColor(red: 1.0, green: 0.42, blue: 0.36, alpha: 1)    // 执法和危险
    static let purple = UIColor(red: 0.76, green: 0.61, blue: 1.0, alpha: 1)   // 走私
    static let sky = UIColor(red: 0.45, green: 0.78, blue: 1.0, alpha: 1)      // 陆运

    static func color(for r: RouteState) -> UIColor {
        if r.smuggling { return purple }
        switch r.mode {
        case .sea: return mint
        case .air: return amber
        case .land: return sky
        }
    }
}

enum RouteBuilder {
    struct Built {
        var node: SCNNode
        var points: [SIMD3<Float>]
        var cumulative: [Float]
    }

    /// 路径上的 3D 点：海运贴着海面，空运拱起一条弧线
    static func points(for r: RouteState) -> [SIMD3<Float>] {
        let n = r.path.count
        guard n > 1 else { return r.path.map { Geo.vector($0, radius: 1.004) } }
        let lift = r.mode == .air ? 0.03 + 0.07 * min(1, r.lengthKm / 9000) : 0
        return r.path.enumerated().map { i, p in
            let t = Double(i) / Double(n - 1)
            let radius = 1.004 + lift * sin(.pi * t)
            return Geo.vector(p, radius: radius)
        }
    }

    static func build(_ r: RouteState) -> Built {
        let pts = points(for: r)
        var cum: [Float] = [0]
        for i in 1..<max(1, pts.count) { cum.append(cum[i - 1] + simd_distance(pts[i], pts[i - 1])) }
        let color = GamePalette.color(for: r)
        let node = SCNNode()
        node.name = "route-\(r.id)"
        let width: Float = r.mode == .air ? 0.0045 : 0.0055
        // 底下一条宽而淡的光晕，上面一条细而亮的线
        if let glow = ribbon(pts, width: width * 3.2, dashed: false) {
            glow.materials = [material(color.withAlphaComponent(0.18))]
            let n = SCNNode(geometry: glow); n.renderingOrder = 2
            node.addChildNode(n)
        }
        if let core = ribbon(pts, width: width, dashed: r.smuggling) {
            core.materials = [material(color.withAlphaComponent(0.78))]
            let n = SCNNode(geometry: core); n.renderingOrder = 3
            node.addChildNode(n)
        }
        // 玻璃管的高光：中间一道细细的白线
        if let hi = ribbon(pts.map { $0 * 1.0006 }, width: width * 0.32, dashed: r.smuggling) {
            hi.materials = [material(UIColor.white.withAlphaComponent(0.6))]
            let n = SCNNode(geometry: hi); n.renderingOrder = 4
            node.addChildNode(n)
        }
        return Built(node: node, points: pts, cumulative: cum)
    }

    private static func material(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = c
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.blendMode = .alpha
        return m
    }

    /// 贴着球面的带状几何
    static func ribbon(_ pts: [SIMD3<Float>], width: Float, dashed: Bool) -> SCNGeometry? {
        guard pts.count > 1 else { return nil }
        var verts: [SCNVector3] = []
        verts.reserveCapacity(pts.count * 2)
        for i in 0..<pts.count {
            let p = pts[i]
            let prev = pts[max(0, i - 1)], next = pts[min(pts.count - 1, i + 1)]
            var dir = next - prev
            if simd_length(dir) < 1e-7 { dir = SIMD3(0, 1, 0) }
            let normal = simd_normalize(p)
            var side = simd_cross(simd_normalize(dir), normal)
            if simd_length(side) < 1e-7 { side = SIMD3(1, 0, 0) }
            side = simd_normalize(side) * (width / 2)
            verts.append(SCNVector3(p + side))
            verts.append(SCNVector3(p - side))
        }
        var idx: [UInt32] = []
        idx.reserveCapacity(pts.count * 6)
        for i in 0..<(pts.count - 1) {
            if dashed && (i / 2) % 2 == 1 { continue }
            let a = UInt32(i * 2), b = a + 1, c = a + 2, d = a + 3
            idx += [a, b, c, c, b, d]
        }
        guard !idx.isEmpty else { return nil }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: verts)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    }

    static func vehicle(_ r: RouteState) -> SCNNode {
        let size: CGFloat = r.mode == .air ? 0.042 : 0.048
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = GlobeTextures.symbol(r.mode.symbol, color: GamePalette.color(for: r))
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.name = "vehicle-\(r.id)"
        n.renderingOrder = 5
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    static func bubble(_ b: Bubble) -> SCNNode {
        let plane = SCNPlane(width: 0.075, height: 0.075)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = GlobeTextures.symbol(b.reward > 1 ? "sparkles" : "sparkle", color: GamePalette.amber, size: 128)
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.name = "bubble-\(b.id)"
        n.renderingOrder = 6
        n.simdPosition = Geo.vector(b.point, radius: 1.03)
        n.constraints = [SCNBillboardConstraint()]
        let up = SCNAction.scale(to: 1.15, duration: 0.6)
        up.timingMode = .easeInEaseOut
        let down = SCNAction.scale(to: 0.9, duration: 0.6)
        down.timingMode = .easeInEaseOut
        n.runAction(.repeatForever(.sequence([up, down])))
        return n
    }

    static func marker(symbol: String, color: UIColor, at p: GeoPoint, size: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = GlobeTextures.symbol(symbol, color: color, size: 96)
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.renderingOrder = 4
        n.simdPosition = Geo.vector(p, radius: 1.012)
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    /// 追捕包围圈：贴着地球的珊瑚色玻璃环，带光晕和高光，缓缓呼吸
    static func ring(center: GeoPoint, radiusKm: Double, color: UIColor) -> SCNNode {
        let c = simd_normalize(Geo.vector(center))
        var up = SIMD3<Float>(0, 1, 0)
        if abs(simd_dot(up, c)) > 0.95 { up = SIMD3<Float>(1, 0, 0) }
        let u = simd_normalize(simd_cross(up, c))
        let v = simd_cross(c, u)
        let theta = Float(min(radiusKm / Geo.earthRadiusKm, Double.pi * 0.95))
        let steps = 144
        let pts: [SIMD3<Float>] = (0...steps).map { i in
            let a = Float(i) / Float(steps) * 2 * Float.pi
            let dir = cos(a) * u + sin(a) * v
            return (cos(theta) * c + sin(theta) * dir) * 1.006
        }
        let node = SCNNode()
        node.name = "hunt-ring"
        if let glow = ribbon(pts, width: 0.022, dashed: false) {
            glow.materials = [material(color.withAlphaComponent(0.16))]
            let n = SCNNode(geometry: glow); n.renderingOrder = 2
            node.addChildNode(n)
        }
        if let core = ribbon(pts, width: 0.006, dashed: false) {
            core.materials = [material(color.withAlphaComponent(0.85))]
            let n = SCNNode(geometry: core); n.renderingOrder = 3
            node.addChildNode(n)
        }
        if let hi = ribbon(pts.map { $0 * 1.0006 }, width: 0.0018, dashed: false) {
            hi.materials = [material(UIColor.white.withAlphaComponent(0.7))]
            let n = SCNNode(geometry: hi); n.renderingOrder = 4
            node.addChildNode(n)
        }
        let dim = SCNAction.fadeOpacity(to: 0.55, duration: 1.1)
        dim.timingMode = .easeInEaseOut
        let bright = SCNAction.fadeOpacity(to: 1, duration: 1.1)
        bright.timingMode = .easeInEaseOut
        node.runAction(.repeatForever(.sequence([dim, bright])))
        return node
    }
}

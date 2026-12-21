import SwiftUI
import SceneKit
import UIKit

// MARK: - 1.14 太空篇的 3D 星球
// 贴图优先用打包时下载的 NASA / USGS 公有领域贴图（planet_moon.jpg 这类）；
// 下载失败或者没有时，用程序画一张（按星球的颜色、陨石坑、云带），保证离线也能看。

struct PlanetSceneView: UIViewRepresentable {
    let planet: SpaceBodyDef
    let colonies: [ColonyDef]
    let outposts: Set<String>
    var spin = true

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        let mode = EnergyMonitor.shared.effective
        // 1.20：省电档不转、只在拖动时才画；均衡档 20 帧慢慢转；流畅档 30 帧
        let turning = spin && mode != .saver
        v.backgroundColor = .clear
        v.antialiasingMode = mode == .smooth ? .multisampling2X : .none
        v.preferredFramesPerSecond = mode == .smooth ? 30 : 20
        v.allowsCameraControl = true
        v.autoenablesDefaultLighting = false
        v.scene = PlanetScene.make(body: planet, colonies: colonies, outposts: outposts, spin: turning)
        v.rendersContinuously = false
        v.isPlaying = turning
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {}

    static func dismantleUIView(_ v: SCNView, coordinator: ()) {
        v.isPlaying = false
        v.scene = nil
    }
}

enum PlanetScene {
    static func make(body: SpaceBodyDef, colonies: [ColonyDef], outposts: Set<String>, spin: Bool) -> SCNScene {
        let scene = SCNScene()
        let planet = SCNNode(geometry: GlobeMesh.sphere(radius: 1, rows: 48, cols: 96))
        let m = SCNMaterial()
        m.diffuse.contents = PlanetTextures.surface(body)
        m.lightingModel = .lambert
        // 1.17：太阳自己发光，不受灯光明暗影响
        if body.id == "sun" { m.emission.contents = m.diffuse.contents; m.lightingModel = .constant }
        planet.geometry?.materials = [m]
        planet.eulerAngles = SCNVector3(0.25, -0.6, 0)
        scene.rootNode.addChildNode(planet)

        // 金星的云层
        if body.id == "venus" {
            let cloud = SCNNode(geometry: GlobeMesh.sphere(radius: 1.03, rows: 32, cols: 64))
            let cm = SCNMaterial()
            cm.diffuse.contents = PlanetTextures.clouds()
            cm.transparency = 0.55
            cm.lightingModel = .lambert
            cm.isDoubleSided = false
            cloud.geometry?.materials = [cm]
            planet.addChildNode(cloud)
            if spin { cloud.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 40))) }
        }

        // 星城：发光的小点，有前哨的是绿的
        for c in colonies {
            let mine = outposts.contains(c.id)
            let dot = SCNNode(geometry: SCNSphere(radius: mine ? 0.045 : 0.032))
            let dm = SCNMaterial()
            let color = mine ? UIColor(red: 0.37, green: 0.95, blue: 0.76, alpha: 1) : UIColor(red: 1, green: 0.82, blue: 0.4, alpha: 1)
            dm.diffuse.contents = color
            dm.emission.contents = color
            dot.geometry?.materials = [dm]
            let n = Geo.vector(GeoPoint(lat: c.lat, lon: c.lon))
            dot.position = SCNVector3(n * 1.02)
            planet.addChildNode(dot)
        }

        if spin { planet.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 70))) }

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1100
        sun.eulerAngles = SCNVector3(-0.3, 0.7, 0)
        scene.rootNode.addChildNode(sun)
        let amb = SCNNode()
        amb.light = SCNLight()
        amb.light?.type = .ambient
        amb.light?.intensity = 220
        scene.rootNode.addChildNode(amb)

        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 38
        cam.position = SCNVector3(0, 0, 3.3)
        scene.rootNode.addChildNode(cam)
        return scene
    }
}

enum PlanetTextures {
    private static var cache: [String: UIImage] = [:]

    static func surface(_ b: SpaceBodyDef) -> UIImage {
        if let img = cache[b.id] { return img }
        var img: UIImage?
        if let name = b.texture, let p = Bundle.main.path(forResource: name, ofType: "jpg") { img = UIImage(contentsOfFile: p) }
        let out = img ?? procedural(b)
        cache[b.id] = out
        return out
    }

    /// 打包时有没有下载到真的贴图（关于页里说明来源用）
    static func hasRealTexture(_ b: SpaceBodyDef) -> Bool {
        guard let name = b.texture else { return false }
        return Bundle.main.path(forResource: name, ofType: "jpg") != nil
    }

    /// 程序画的星球：底色、明暗斑块、陨石坑或者条带
    static func procedural(_ b: SpaceBodyDef) -> UIImage {
        let w = 512, h = 256
        var rng = SeededRNG(seed: b.id.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) })
        let base = UIColor(red: b.color[0], green: b.color[1], blue: b.color[2], alpha: 1)
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { ctx in
            let g = ctx.cgContext
            base.setFill()
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            if b.id == "sun" {
                // 1.17：太阳表面的米粒组织和几个黑子，没有陨石坑
                for _ in 0..<900 {
                    let r = CGFloat(2 + rng.double() * 5)
                    let x = CGFloat(rng.double()) * CGFloat(w), y = CGFloat(rng.double()) * CGFloat(h)
                    UIColor(red: 1, green: 0.85 + 0.15 * rng.double(), blue: 0.45, alpha: 0.18 + 0.2 * rng.double()).setFill()
                    g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
                for _ in 0..<5 {
                    let r = CGFloat(3 + rng.double() * 6)
                    let x = CGFloat(rng.double()) * CGFloat(w), y = CGFloat(h) * CGFloat(0.3 + 0.4 * rng.double())
                    UIColor(red: 0.45, green: 0.18, blue: 0.05, alpha: 0.8).setFill()
                    g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                }
                return
            }
            if b.id == "venus" {
                for i in 0..<18 {
                    let y = CGFloat(i) * CGFloat(h) / 18
                    UIColor(white: rng.double() > 0.5 ? 1 : 0.4, alpha: 0.08 + 0.1 * rng.double()).setFill()
                    g.fill(CGRect(x: 0, y: y, width: CGFloat(w), height: CGFloat(h) / 18 * CGFloat(0.6 + rng.double())))
                }
                return
            }
            // 大块的明暗
            for _ in 0..<40 {
                let r = CGFloat(20 + rng.double() * 70)
                let x = CGFloat(rng.double()) * CGFloat(w), y = CGFloat(rng.double()) * CGFloat(h)
                UIColor(white: rng.double() > 0.5 ? 1 : 0, alpha: 0.06 + 0.08 * rng.double()).setFill()
                g.fillEllipse(in: CGRect(x: x - r, y: y - r * 0.6, width: r * 2, height: r * 1.2))
            }
            // 陨石坑
            let craters = b.id == "mars" ? 60 : 160
            for _ in 0..<craters {
                let r = CGFloat(2 + pow(rng.double(), 3) * 16)
                let x = CGFloat(rng.double()) * CGFloat(w), y = CGFloat(rng.double()) * CGFloat(h)
                UIColor(white: 0, alpha: 0.16).setFill()
                g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                UIColor(white: 1, alpha: 0.12).setStroke()
                g.setLineWidth(1)
                g.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            // 火星的极冠
            if b.id == "mars" {
                UIColor(white: 1, alpha: 0.75).setFill()
                g.fill(CGRect(x: 0, y: 0, width: w, height: 10))
                g.fill(CGRect(x: 0, y: h - 8, width: w, height: 8))
            }
        }
    }

    static func clouds() -> UIImage {
        if let img = cache["venus-clouds"] { return img }
        var rng = SeededRNG(seed: 4242)
        let w = 512, h = 256
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { ctx in
            let g = ctx.cgContext
            UIColor(red: 1, green: 0.93, blue: 0.78, alpha: 1).setFill()
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for _ in 0..<90 {
                let x = CGFloat(rng.double()) * CGFloat(w), y = CGFloat(rng.double()) * CGFloat(h)
                let rw = CGFloat(40 + rng.double() * 160), rh = CGFloat(4 + rng.double() * 14)
                UIColor(red: 0.85, green: 0.7, blue: 0.45, alpha: 0.18).setFill()
                g.fillEllipse(in: CGRect(x: x - rw / 2, y: y - rh / 2, width: rw, height: rh))
            }
        }
        cache["venus-clouds"] = img
        return img
    }
}

import SwiftUI
import MapLibre
import CoreLocation

// MARK: - 离线街景（MapLibre + 离线包）
// 断网时追击画面用它：读手机里下载好的 OpenStreetMap 离线包，能缩放、能旋转、能倾斜。
// 路线和出口用 MapLibre 自己的线和标记画；右下角保留 OpenStreetMap 的署名。

struct StreetLine: Equatable {
    let id: String
    let coords: [CLLocationCoordinate2D]
    let color: UIColor
    let width: CGFloat
    let alpha: CGFloat

    static func == (a: StreetLine, b: StreetLine) -> Bool {
        a.id == b.id && a.coords.count == b.coords.count && a.color == b.color && a.width == b.width && a.alpha == b.alpha
    }
}

struct StreetMark: Equatable {
    let id: String
    let coord: CLLocationCoordinate2D
    let symbol: String
    let color: UIColor
    let size: CGFloat

    static func == (a: StreetMark, b: StreetMark) -> Bool {
        a.id == b.id && a.coord.latitude == b.coord.latitude && a.coord.longitude == b.coord.longitude && a.symbol == b.symbol && a.color == b.color
    }
}

struct OfflineStreetMap: UIViewRepresentable {
    let center: CLLocationCoordinate2D
    var lines: [StreetLine] = []
    var marks: [StreetMark] = []
    /// 想让镜头看过去的点（玩家选了一条路时）
    var focus: CLLocationCoordinate2D? = nil
    var onTapMark: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MLNMapView {
        OfflinePackManager.shared.start()
        let v = MLNMapView(frame: .zero, styleURL: OfflineMapSource.styleURL)
        v.delegate = context.coordinator
        v.backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 1)
        v.logoView.isHidden = true            // 保留署名按钮（attributionButton）
        v.compassView.isHidden = true
        v.minimumZoomLevel = 9
        v.maximumZoomLevel = 17.5
        v.setCenter(center, zoomLevel: 13.4, animated: false)
        let cam = v.camera
        cam.pitch = 50
        cam.heading = 20
        v.setCamera(cam, animated: false)
        context.coordinator.map = v
        return v
    }

    func updateUIView(_ v: MLNMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync()
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: OfflineStreetMap
        weak var map: MLNMapView?
        private var styleReady = false
        private var lastLines: [StreetLine] = []
        private var lastMarks: [StreetMark] = []
        private var lineStyle: [ObjectIdentifier: StreetLine] = [:]
        private var lastFocus: CLLocationCoordinate2D?

        init(_ p: OfflineStreetMap) { parent = p }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            styleReady = true
            lastLines = []; lastMarks = []
            sync()
        }

        func sync() {
            guard let v = map, styleReady else { return }
            if parent.lines != lastLines || parent.marks != lastMarks {
                if let old = v.annotations { v.removeAnnotations(old) }
                lineStyle = [:]
                var add: [MLNAnnotation] = []
                for l in parent.lines where l.coords.count > 1 {
                    var cs = l.coords
                    let pl = MLNPolyline(coordinates: &cs, count: UInt(cs.count))
                    lineStyle[ObjectIdentifier(pl)] = l
                    add.append(pl)
                }
                for m in parent.marks {
                    let a = MarkAnnotation(m)
                    add.append(a)
                }
                v.addAnnotations(add)
                lastLines = parent.lines
                lastMarks = parent.marks
            }
            if let f = parent.focus, lastFocus?.latitude != f.latitude || lastFocus?.longitude != f.longitude {
                lastFocus = f
                let mid = CLLocationCoordinate2D(latitude: (f.latitude + parent.center.latitude) / 2,
                                                 longitude: (f.longitude + parent.center.longitude) / 2)
                let cam = v.camera
                cam.centerCoordinate = mid
                v.setCamera(cam, withDuration: 0.8, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
            }
        }

        func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
            lineStyle[ObjectIdentifier(annotation)]?.color ?? .white
        }

        func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat {
            lineStyle[ObjectIdentifier(annotation)]?.width ?? 3
        }

        func mapView(_ mapView: MLNMapView, alphaForShapeAnnotation annotation: MLNShape) -> CGFloat {
            lineStyle[ObjectIdentifier(annotation)]?.alpha ?? 1
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard let a = annotation as? MarkAnnotation else { return nil }
            let v = MLNAnnotationView(reuseIdentifier: nil)
            let s = a.mark.size
            v.frame = CGRect(x: 0, y: 0, width: s, height: s)
            let dot = UIView(frame: v.bounds)
            dot.backgroundColor = a.mark.color.withAlphaComponent(0.92)
            dot.layer.cornerRadius = s / 2
            dot.layer.borderColor = UIColor.white.withAlphaComponent(0.85).cgColor
            dot.layer.borderWidth = 1.2
            dot.layer.shadowColor = a.mark.color.cgColor
            dot.layer.shadowRadius = 6
            dot.layer.shadowOpacity = 0.9
            dot.layer.shadowOffset = .zero
            v.addSubview(dot)
            let img = UIImageView(image: UIImage(systemName: a.mark.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: s * 0.42, weight: .bold)))
            img.tintColor = .white
            img.contentMode = .center
            img.frame = v.bounds
            v.addSubview(img)
            return v
        }

        func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool { false }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            mapView.deselectAnnotation(annotation, animated: false)
            if let a = annotation as? MarkAnnotation { parent.onTapMark?(a.mark.id) }
        }
    }

    final class MarkAnnotation: NSObject, MLNAnnotation {
        let mark: StreetMark
        init(_ m: StreetMark) { mark = m }
        var coordinate: CLLocationCoordinate2D { mark.coord }
        var title: String? { nil }
    }
}

/// 离线地图的署名（开源许可要求一直显示）
struct OSMAttribution: View {
    var body: some View {
        Text(LD(OfflineMapSource.attribution)).font(.system(size: 9, weight: .medium))
            .glassText(.white.opacity(0.75))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .gameCapsule()
    }
}

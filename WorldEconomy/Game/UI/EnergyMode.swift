import Foundation
import Combine
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - 画面档位：控制发热和耗电
// 地图和模拟每秒刷新多少次、地图上放多少个城市标记、要不要立体地形，都按档位来。
// 手机变热或者开了低电量模式时，自动降到「省电」，凉下来再回到玩家选的档位。

enum EnergyMode: String, CaseIterable, Identifiable {
    case smooth, balanced, saver

    var id: String { rawValue }
    static let key = "darkcurrent.energy"

    var name: String {
        switch self {
        case .smooth: return LS("流畅")
        case .balanced: return LS("均衡")
        case .saver: return LS("省电")
        }
    }

    /// 时间推进（模拟）每秒几次
    var simFPS: Float {
        switch self { case .smooth: return 60; case .balanced: return 30; case .saver: return 20 }
    }
    /// 卫星图上的船、飞机、卡车每秒挪几次
    var vehicleHz: Float {
        switch self { case .smooth: return 30; case .balanced: return 10; case .saver: return 4 }
    }
    /// 顶部数字（日期、资金）多久刷新一次
    var publishInterval: CFTimeInterval {
        switch self { case .smooth: return 0.25; case .balanced: return 0.5; case .saver: return 1.0 }
    }
    /// 卫星图视野里最多放几个城市、港口、机场
    var placeCap: Int {
        switch self { case .smooth: return 300; case .balanced: return 150; case .saver: return 60 }
    }
    /// 卫星图用立体地形
    var realisticElevation: Bool { self != .saver }
    /// 离线地球的帧率
    var globeFPS: Int {
        switch self { case .smooth: return 60; case .balanced: return 30; case .saver: return 20 }
    }
}

@MainActor
final class EnergyMonitor: ObservableObject {
    static let shared = EnergyMonitor()

    @Published private(set) var thermal: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @Published private(set) var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published var chosen: EnergyMode {
        didSet { UserDefaults.standard.set(chosen.rawValue, forKey: EnergyMode.key) }
    }

    private var subs: [NSObjectProtocol] = []

    private init() {
        chosen = EnergyMode(rawValue: UserDefaults.standard.string(forKey: EnergyMode.key) ?? "") ?? .balanced
        let nc = NotificationCenter.default
        subs.append(nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { EnergyMonitor.shared.refresh() }
        })
        subs.append(nc.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { EnergyMonitor.shared.refresh() }
        })
    }

    private func refresh() {
        let t = ProcessInfo.processInfo.thermalState
        let lp = ProcessInfo.processInfo.isLowPowerModeEnabled
        if t != thermal { thermal = t }
        if lp != lowPower { lowPower = lp }
    }

    /// 手机热了或开了低电量模式：自动省电
    var forcedSaver: Bool { lowPower || thermal == .serious || thermal == .critical }

    /// 实际用的档位
    var effective: EnergyMode {
        if forcedSaver { return .saver }
        if thermal == .fair && chosen == .smooth { return .balanced }
        return chosen
    }

    /// 菜单里显示的文字
    var label: String {
        let e = effective
        if e != chosen {
            return LS("画面：{0}（{1}，暂时{2}）", chosen.name, lowPower ? LS("低电量") : LS("手机偏热"), e.name)
        }
        return LS("画面：{0}", e.name)
    }

    func cycle() {
        let all = EnergyMode.allCases
        let i = all.firstIndex(of: chosen) ?? 0
        chosen = all[(i + 1) % all.count]
    }
}

// MARK: - 1.17 记下最后一次碰屏幕的时间
// 装在窗口上的手势识别器，只记时间，一碰就放手，不拦任何点击和滑动。

@MainActor
final class TouchWatcher: UIGestureRecognizer {
    static var last: CFTimeInterval = CACurrentMediaTime()
    private static var installed = false

    static func install() {
        guard !installed else { return }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let w = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let g = TouchWatcher(target: nil, action: nil)
        g.cancelsTouchesInView = false
        g.delaysTouchesBegan = false
        g.delaysTouchesEnded = false
        w.addGestureRecognizer(g)
        installed = true
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        Self.last = CACurrentMediaTime()
        state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}

import Foundation
import SwiftUI
import UIKit
import Darwin

// MARK: - 1.20.1 降温开关和真机发热记录
// 船动不动、省电档的玻璃怎么画、要不要在后台记下发热数据，都在这里。

/// 卫星图和离线地球上的船、飞机、卡车动不动
enum ShipMotion: String, CaseIterable, Identifiable {
    case auto, on, off
    var id: String { rawValue }
    static let key = "darkcurrent.shipMotion"

    /// 当前选择（启动时读一次，改的时候同步更新，免得每次刷新都读设置）
    static var current: ShipMotion = ShipMotion(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .auto {
        didSet { UserDefaults.standard.set(current.rawValue, forKey: key) }
    }

    var name: String {
        switch self {
        case .auto: return LS("跟档位")
        case .on: return LS("一直动")
        case .off: return LS("不动")
        }
    }

    /// 这个档位下船要不要逐帧挪：跟档位时，省电档不动
    static func moving(_ mode: EnergyMode) -> Bool {
        switch current {
        case .on: return true
        case .off: return false
        case .auto: return mode != .saver
        }
    }
}

/// 界面玻璃怎么画：省电档默认用画出来的玻璃（颜色、高光、描边都在，只是不实时模糊背后的地图）
enum GlassBudget {
    static let key = "darkcurrent.drawnGlassSaver"
    static var drawnInSaver: Bool = UserDefaults.standard.object(forKey: key) as? Bool ?? true {
        didSet { UserDefaults.standard.set(drawnInSaver, forKey: key) }
    }
    /// 现在是不是画出来的玻璃（GameController 在档位变化时更新）
    static var drawn = false

    @MainActor
    static func update(_ mode: EnergyMode) {
        drawn = mode == .saver && drawnInSaver
    }
}

// MARK: - 真机发热记录

/// 每 10 秒记一行：手机温度档、低电量、画面档位、app 的 CPU 占用和内存、
/// 模拟每秒几帧、界面每秒刷新几次、地图上的船每秒挪几次、地图每秒重建几次、标记和线有多少。
/// 默认关；打开后存在 app 自己的缓存目录里，最多留 3000 行（约 8 小时），可以导出发给开发者。
@MainActor
final class HeatRecorder {
    static let shared = HeatRecorder()
    static let key = "darkcurrent.heatLog"

    var isOn: Bool { UserDefaults.standard.bool(forKey: Self.key) }
    private var timer: Timer?
    private var lastWrite: CFTimeInterval = 0

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("DarkCurrent-heat-log.csv")
    }

    func setOn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.key)
        PerfProbe.recording = on
        on ? start() : stop()
    }

    func startIfNeeded() {
        guard isOn else { return }
        PerfProbe.recording = true
        start()
    }

    private func start() {
        guard timer == nil else { return }
        trim()
        if !FileManager.default.fileExists(atPath: Self.fileURL.path) {
            let head = "time,thermal,low_power,mode,chosen,ship_motion,drawn_glass,app_cpu_pct,mem_mb,sim_fps,frame_ms,publish_s,vehicle_moves_s,map_rebuild_s,annotations,overlays,map_kind,speed\n"
            try? head.data(using: .utf8)?.write(to: Self.fileURL)
        }
        lastWrite = CACurrentMediaTime()
        _ = PerfProbe.takeTotals()
        _ = Self.cpuTotal()
        let t = Timer(timeInterval: 10, repeats: true) { _ in
            MainActor.assumeIsolated { HeatRecorder.shared.write() }
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 游戏里其它地方告诉记录器现在的状态
    static var mapKind = "-"
    static var speed: Double = 0

    private func write() {
        let now = CACurrentMediaTime()
        let span = max(1, now - lastWrite)
        lastWrite = now
        let t = PerfProbe.takeTotals()
        let m = EnergyMonitor.shared
        let thermal: String
        switch m.thermal {
        case .nominal: thermal = "nominal"
        case .fair: thermal = "fair"
        case .serious: thermal = "serious"
        case .critical: thermal = "critical"
        @unknown default: thermal = "?"
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        let cpu = Self.cpuPercent(span)
        let cols: [String] = [
            f.string(from: Date()), thermal, m.lowPower ? "1" : "0", m.effective.rawValue, m.chosen.rawValue,
            ShipMotion.current.rawValue, GlassBudget.drawn ? "1" : "0",
            String(format: "%.1f", cpu), String(format: "%.0f", Self.memoryMB()),
            String(format: "%.1f", Double(t.frames) / span), String(format: "%.2f", t.frames > 0 ? t.busy / Double(t.frames) * 1000 : 0),
            String(format: "%.2f", Double(t.counts[0]) / span), String(format: "%.1f", Double(t.counts[1]) / span),
            String(format: "%.2f", Double(t.counts[2]) / span),
            "\(SatelliteMapCoordinator.markCount)", "\(SatelliteMapCoordinator.overlayCount)", Self.mapKind,
            String(format: "%.1f", Self.speed)
        ]
        let line = cols.joined(separator: ",") + "\n"
        if let h = try? FileHandle(forWritingTo: Self.fileURL), let d = line.data(using: .utf8) {
            h.seekToEndOfFile()
            h.write(d)
            try? h.close()
        }
    }

    private func trim() {
        guard let s = try? String(contentsOf: Self.fileURL, encoding: .utf8) else { return }
        let lines = s.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > 3000, let head = lines.first else { return }
        let keep = [head] + lines.suffix(2500)
        try? (keep.joined(separator: "\n") + "\n").data(using: .utf8)?.write(to: Self.fileURL)
    }

    func clear() {
        try? FileManager.default.removeItem(at: Self.fileURL)
        if timer != nil { stop(); start() }
    }

    var lineCount: Int {
        guard let s = try? String(contentsOf: Self.fileURL, encoding: .utf8) else { return 0 }
        return max(0, s.split(separator: "\n").count - 1)
    }

    // MARK: CPU 和内存

    private static var lastCPU: Double = 0

    /// 这个进程所有线程累计用掉的 CPU 秒数
    static func cpuTotal() -> Double {
        var info = task_thread_times_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_thread_times_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_THREAD_TIMES_INFO), $0, &count) }
        }
        var basic = mach_task_basic_info()
        var bcount = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let kb = withUnsafeMutablePointer(to: &basic) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(bcount)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &bcount) }
        }
        var total = 0.0
        if kr == KERN_SUCCESS {
            // 活着的线程
            total += Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1e6
            total += Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1e6
        }
        if kb == KERN_SUCCESS {
            // 已经结束的线程
            total += Double(basic.user_time.seconds) + Double(basic.user_time.microseconds) / 1e6
            total += Double(basic.system_time.seconds) + Double(basic.system_time.microseconds) / 1e6
        }
        return total
    }

    /// 上次到现在平均占用了几成 CPU（100 = 满一个核）
    static func cpuPercent(_ span: Double) -> Double {
        let now = cpuTotal()
        defer { lastCPU = now }
        guard lastCPU > 0 else { return 0 }
        return max(0, (now - lastCPU) / span * 100)
    }

    static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}

// MARK: - 设置里的「降温」一组

struct HeatSettingsGroup: View {
    @State private var motion = ShipMotion.current
    @State private var drawn = GlassBudget.drawnInSaver
    @State private var logOn = HeatRecorder.shared.isOn
    @State private var lines = HeatRecorder.shared.lineCount

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LS("航线上的船")).font(.subheadline.weight(.semibold)).glassText()
            HStack(spacing: 8) {
                ForEach(ShipMotion.allCases) { m in
                    pill(m.name, motion == m) { motion = m; ShipMotion.current = m }
                }
            }
            Text(LS("跟档位：省电档船停在航线上，每 20 秒挪一次位置；流畅和均衡照常跑。船不动时地图几乎不用重画，最凉快。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(get: { drawn }, set: { drawn = $0; GlassBudget.drawnInSaver = $0; GlassBudget.update(EnergyMonitor.shared.effective) })) {
                Text(LS("省电档用画出来的玻璃")).font(.subheadline).glassText()
            }
            .tint(GameColor.purple)
            Text(LS("颜色、高光和描边都在，只是不实时模糊背后的地图。地图在动时实时玻璃每块都要跟着重画。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(get: { logOn }, set: { logOn = $0; HeatRecorder.shared.setOn($0); lines = HeatRecorder.shared.lineCount })) {
                Text(LS("记录发热数据")).font(.subheadline).glassText()
            }
            .tint(GameColor.coral)
            Text(LS("打开后每 10 秒记一行：手机温度档、画面档位、CPU 占用、地图每秒重画几次。只存在这台手机上，导出后发给开发者就知道是哪里在发热。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if lines > 0 {
                HStack(spacing: 8) {
                    ShareLink(item: HeatRecorder.fileURL) {
                        Text(LS("导出发热记录（{0} 行）", lines)).font(.caption.weight(.bold)).glassText(GameColor.coral)
                            .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle()).gameCapsule(tint: GameColor.coral, interactive: true)
                    pill(LS("清除"), false) { HeatRecorder.shared.clear(); lines = HeatRecorder.shared.lineCount }
                }
            }
        }
        .onAppear { lines = HeatRecorder.shared.lineCount }
    }

    private func pill(_ t: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.caption.weight(.semibold)).glassText(on ? GameColor.purple : .white.opacity(0.85))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.purple : nil, interactive: true)
    }
}


// MARK: - 1.21 设置里的「界面」：新界面（地图为主）或经典界面

struct UIStyleRow: View {
    @AppStorage(UIStyle.key) private var style = "mapFirst"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("界面")).font(.subheadline.weight(.semibold)).glassText()
            HStack(spacing: 8) {
                pill(LS("地图为主"), style != "classic") { style = "mapFirst" }
                pill(LS("经典"), style == "classic") { style = "classic" }
            }
            Text(LS("地图为主：钱和天数在灵动岛两侧，按钮收进右下角的球，点国家出现玻璃透镜，要你决定的事占满全屏。经典：1.20 的顶栏、底栏和国家卡。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func pill(_ t: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.caption.weight(.semibold)).glassText(on ? GameColor.purple : .white.opacity(0.85))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.purple : nil, interactive: true)
    }
}

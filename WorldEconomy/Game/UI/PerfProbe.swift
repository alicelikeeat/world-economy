import Foundation
import QuartzCore

// MARK: - 1.20 性能探针（只在测试时用 -dcperf 1 打开）
// 每 5 秒在控制台打一行 DCPERF：模拟每秒几帧、每帧平均耗时、界面每秒刷新几次、地图上的船每秒挪几次、地图每秒重建几次。
// 玩家不会看到，打开时也只是加减几个计数。

@MainActor
enum PerfProbe {
    enum Counter: Int { case publish, vehicleMove, rebuild, body }
    static let on = UserDefaults.standard.bool(forKey: "dcperf")
    private static var frames = 0
    private static var busy: CFTimeInterval = 0
    private static var started: CFTimeInterval = 0
    private static var windowStart: CFTimeInterval = 0
    private static var counts = [0, 0, 0, 0]

    static func frame(start t: CFTimeInterval) {
        guard on else { return }
        started = CACurrentMediaTime()
        if windowStart == 0 { windowStart = started }
        frames += 1
    }

    static func frameEnd() {
        guard on else { return }
        let now = CACurrentMediaTime()
        busy += now - started
        let span = now - windowStart
        guard span >= 5 else { return }
        let f = Double(frames)
        let line = String(format: "DCPERF fps=%.1f frame_ms=%.2f publish_s=%.1f vehicle_moves_s=%.1f map_rebuild_s=%.2f body_s=%.1f",
                          f / span, frames > 0 ? busy / f * 1000 : 0,
                          Double(counts[0]) / span, Double(counts[1]) / span, Double(counts[2]) / span, Double(counts[3]) / span)
        print(line)
        frames = 0; busy = 0; counts = [0, 0, 0, 0]; windowStart = now
    }

    static func count(_ c: Counter, _ n: Int = 1) {
        guard on else { return }
        counts[c.rawValue] += n
    }
}

import Foundation
import UIKit
import MetricKit

// MARK: - 1.13：闪退保护
// 1. 打开存档前记一笔「正在打开」，顺利跑满 20 秒、或者玩家自己切走 app 时擦掉。
//    下次启动时这笔还在，说明上次打开存档时 app 直接退了：主界面会提供「安全打开」（离线地球 + 省电画面）。
// 2. iPhone 会在下次启动时把系统记下的闪退报告交给 app（MetricKit），存在 app 的文稿里，
//    设置里可以一键导出，发给开发者看是哪一行代码出的问题。

final class CrashGuard: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashGuard()

    private let d = UserDefaults.standard
    private let openingKey = "darkcurrent.openingSave"
    private let crashedKey = "darkcurrent.lastOpenCrashed"
    private var started = false

    /// app 启动时调一次
    func start() {
        guard !started else { return }
        started = true
        if d.bool(forKey: openingKey) {
            d.set(true, forKey: crashedKey)
            d.set(false, forKey: openingKey)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.d.set(false, forKey: self?.openingKey ?? "")
        }
        MXMetricManager.shared.add(self)
    }

    /// 上次打开存档时 app 没跑稳就退出了
    var lastOpenCrashed: Bool { d.bool(forKey: crashedKey) }

    func clearCrashFlag() { d.set(false, forKey: crashedKey) }

    func willOpenSave() {
        d.set(true, forKey: openingKey)
        d.synchronize()
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.openedFine() }
    }

    private func openedFine() {
        guard d.bool(forKey: openingKey) else { return }
        d.set(false, forKey: openingKey)
        d.set(false, forKey: crashedKey)
    }

    // MARK: 系统的闪退报告

    static var reportsDir: URL {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("CrashReports", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func reports() -> [URL] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: reportsDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func clearReports() {
        for u in reports() { try? FileManager.default.removeItem(at: u) }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            let crashes = p.crashDiagnostics?.count ?? 0
            let other = (p.hangDiagnostics?.count ?? 0) + (p.cpuExceptionDiagnostics?.count ?? 0) + (p.diskWriteExceptionDiagnostics?.count ?? 0)
            guard crashes + other > 0 else { continue }
            let f = DateFormatter()
            f.dateFormat = "yyyyMMdd-HHmmss"
            f.locale = Locale(identifier: "en_US_POSIX")
            let name = "DarkCurrent-\(crashes > 0 ? "crash" : "hang")-\(f.string(from: p.timeStampEnd)).json"
            try? p.jsonRepresentation().write(to: Self.reportsDir.appendingPathComponent(name), options: .atomic)
        }
    }
}

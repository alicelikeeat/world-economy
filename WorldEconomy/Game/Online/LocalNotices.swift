import Foundation
import UserNotifications

// MARK: - 1.19 本地通知
// 只用本机通知，不需要服务器。默认关着，你在设置里打开时才问系统要权限。
// 游戏在后台不会继续算，所以通知只提醒「回来看看」：离线收益攒满了、有事等你决定、国家还在重组期。
// 一回到游戏，还没发出的通知全部取消。

enum LocalNotices {
    static let key = "darkcurrent.notices"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: key) }

    /// 打开提醒：先问系统，用户不同意就关回去
    static func requestEnable(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            DispatchQueue.main.async {
                UserDefaults.standard.set(ok, forKey: key)
                done(ok)
            }
        }
    }

    static func clear() {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        c.removeAllDeliveredNotifications()
        c.setBadgeCount(0)
    }

    /// 离开游戏时排好提醒
    static func schedule(for e: GameEngine) {
        clear()
        guard enabled, !e.state.outcome.isOver else { return }
        if e.canEarnOffline && OfflineRules.enabled {
            add("offline", after: OfflineRules.fullAfter, LS("离线收益攒满了：AI 代管最多替你算 30 天，回来看看吧"))
        }
        if let p = e.state.pending {
            add("pending", after: 30 * 60, LS("有一件事等你决定：{0}", LD(p.title)))
        }
        if let n = e.myNation, let ds = e.myEcon?.distress {
            add("distress", after: 2 * 3600, LS("{0}还在重组期，还剩 {1} 天。游戏里的时间要等你回来才会走。", n.name, max(0, ds.until - e.state.dayInt)))
        } else if let n = e.myPlanetStates.first(where: { $0.econ?.distress != nil }), let ds = n.econ?.distress {
            add("distress", after: 2 * 3600, LS("{0}还在重组期，还剩 {1} 天。游戏里的时间要等你回来才会走。", LD(n.name), max(0, ds.until - e.state.dayInt)))
        }
    }

    private static func add(_ id: String, after seconds: Double, _ text: String) {
        let c = UNMutableNotificationContent()
        c.title = LS("暗流")
        c.body = text
        c.sound = .default
        let t = UNTimeIntervalNotificationTrigger(timeInterval: max(60, seconds), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "dc.notice." + id, content: c, trigger: t))
    }
}

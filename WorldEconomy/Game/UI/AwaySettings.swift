import SwiftUI

// MARK: - 1.19 设置里的离线收益和提醒（单独一个小 View，设置页的结构不会变深）

struct AwaySettings: View {
    @AppStorage(OfflineRules.key) private var offline = true
    @AppStorage(LocalNotices.key) private var notices = false
    @State private var denied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $offline) {
                Text(LS("离线收益")).font(.subheadline).glassText()
            }
            .tint(GameColor.sky)
            Text(LS("开着 AI 代管离开游戏时，回来按最近每天平均收益的一半补上。离开 1 小时算 2 天，最多算 30 天。游戏在后台不运行，不费电。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(get: { notices }, set: { on in
                if on {
                    LocalNotices.requestEnable { ok in notices = ok; denied = !ok }
                } else {
                    notices = false
                    LocalNotices.clear()
                }
            })) {
                Text(LS("提醒")).font(.subheadline).glassText()
            }
            .tint(GameColor.sky)
            Text(LS("离线收益攒满了、有事等你决定、国家在重组期时，发一条本机通知提醒你回来。不联网，不需要账号。"))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if denied {
                Text(LS("系统没有允许通知。可以在 iPhone 的「设置」→「通知」→「暗流」里打开。"))
                    .font(.caption).glassText(GameColor.amber).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 回到游戏时的离线收益卡片
struct OfflineCard: View {
    let r: OfflineReport
    let close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz.fill").glassText(GameColor.sky)
                Text(LS("欢迎回来")).font(.headline).glassText()
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).glassText(.white.opacity(0.8)).padding(8).contentShape(Circle())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: nil, interactive: true)
            }
            Text(LS("你离开了 {0}，AI 代管替你赚了 {1}。", OfflineCard.duration(r.minutes), Money.format(r.amount)))
                .font(.subheadline.weight(.semibold)).glassText(GameColor.mint).fixedSize(horizontal: false, vertical: true)
            Text(LS("按最近每天平均收益的一半、{0} 天估算。游戏在后台没有运行。", Int(r.days.rounded())))
                .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard(tint: GameColor.sky)
        .auroraEdge(20, id: "offline:\(r.minutes):\(Int(r.amount))")
        .frame(maxWidth: 420)
    }

    static func duration(_ minutes: Int) -> String {
        minutes < 60 ? LS("{0} 分钟", minutes) : (minutes < 60 * 48 ? LS("{0} 小时", minutes / 60) : LS("{0} 天", minutes / 1440))
    }
}

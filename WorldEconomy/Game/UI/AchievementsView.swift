import SwiftUI

// MARK: - 成就：跨局保存、勋章墙、解锁提示
// 成就在引擎里判定（作弊局和旁观局不算），这里负责记下来：哪天、在哪当总部、第几天、什么难度。

struct AchievementRecord: Codable, Hashable {
    var date: Date
    var hq: String
    var day: Int
    var difficulty: String
}

@MainActor
final class AchievementStore: ObservableObject {
    static let shared = AchievementStore()
    private let key = "darkcurrent.achievements.v1"
    @Published private(set) var records: [String: AchievementRecord] = [:]

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let r = try? JSONDecoder().decode([String: AchievementRecord].self, from: d) { records = r }
    }

    func has(_ id: String) -> Bool { records[id] != nil }

    /// 记下新拿到的成就，返回第一次拿到的那些
    @discardableResult
    func record(_ ids: [String], hq: String, day: Int, difficulty: String) -> [String] {
        var new: [String] = []
        for id in ids where records[id] == nil {
            records[id] = AchievementRecord(date: Date(), hq: hq, day: day, difficulty: difficulty)
            new.append(id)
        }
        if !new.isEmpty, let d = try? JSONEncoder().encode(records) { UserDefaults.standard.set(d, forKey: key) }
        return new
    }

    var cfg: ExpansionConfig { GameConfig.shared.expansion }

    /// 拿到过任意一枚传说勋章
    var legendEarned: Bool { cfg.achievements.contains { $0.category == "legend" && has($0.id) } }

    func unlocked(_ d: DifficultyDef) -> Bool {
        guard let u = d.unlock else { return true }
        return u == "legend" ? legendEarned : has(u)
    }

    /// 已经解锁的开局选项
    var startOptions: [StartOptionDef] { cfg.startOptions.filter { has($0.from) } }

    /// 称号：最近拿到的一枚传说勋章
    var title: String? {
        cfg.achievements.filter { $0.reward == "title" && has($0.id) }
            .max { (records[$0.id]?.date ?? .distantPast) < (records[$1.id]?.date ?? .distantPast) }?.name
    }

    func count(_ category: String? = nil) -> (got: Int, total: Int) {
        let list = cfg.achievements.filter { category == nil || $0.category == category }
        return (list.filter { has($0.id) }.count, list.count)
    }
}

enum MedalStyle {
    static func color(_ tier: String) -> Color {
        switch tier {
        case "gold": return Color(red: 1.0, green: 0.84, blue: 0.35)
        case "silver": return Color(red: 0.82, green: 0.87, blue: 0.95)
        default: return Color(red: 0.86, green: 0.58, blue: 0.38)
        }
    }
}

/// 一枚玻璃勋章
struct GlassMedal: View {
    let a: AchievementDef
    let earned: Bool
    var size: CGFloat = 54

    var body: some View {
        let c = MedalStyle.color(a.tier)
        ZStack {
            Circle().fill(RadialGradient(colors: [c.opacity(earned ? 0.55 : 0.08), c.opacity(earned ? 0.12 : 0.02)],
                                         center: .topLeading, startRadius: 2, endRadius: size))
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(earned ? 0.9 : 0.25), c.opacity(earned ? 0.7 : 0.15)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            Image(systemName: earned || !a.isHidden ? AchievementDef.categorySymbol(a.category) : "questionmark")
                .font(.system(size: size * 0.36, weight: .bold))
                .glassText(earned ? c : .white.opacity(0.35))
        }
        .frame(width: size, height: size)
        .gameGlass(Circle(), tint: earned ? c : nil)
        .shadow(color: earned ? c.opacity(0.55) : .clear, radius: 8)
    }
}

/// 勋章墙
struct AchievementsSheet: View {
    @ObservedObject var store = AchievementStore.shared
    @State private var category = "empire"
    @Namespace private var ns
    private let world = WorldData.shared
    private let cfg = GameConfig.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        header
                        tabs
                        let list = cfg.expansion.achievements.filter { $0.category == category }
                        VStack(spacing: 8) {
                            ForEach(list) { a in row(a) }
                        }
                        rewards
                    }
                    .padding(16)
                }
            }
            .navigationTitle(LS("勋章墙"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .legacySheetGlass()
    }

    private var header: some View {
        let all = store.count()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(all.got)").font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit().glassText(GameColor.amber)
                Text(LS("/ {0} 枚", all.total)).font(.headline).glassText(.white.opacity(0.7))
                Spacer()
                if let t = store.title {
                    Label(LS("称号 · {0}", t), systemImage: "sparkles").font(.caption.weight(.bold)).glassText(GameColor.purple)
                        .padding(.horizontal, 10).padding(.vertical, 5).gameCapsule(tint: GameColor.purple)
                }
            }
            GlassMeter(value: Double(all.got) / Double(max(1, all.total)), color: GameColor.amber, height: 6)
            Text(LS("开过作弊的局、AI 旁观的局都不算。传说勋章在拿到之前不显示条件。"))
                .font(.caption).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22, tint: GameColor.amber)
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(AchievementDef.categories, id: \.self) { c in
                let n = store.count(c)
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { category = c }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: AchievementDef.categorySymbol(c)).font(.system(size: 14, weight: .semibold))
                        Text(LD(AchievementDef.categoryName(c))).font(.caption2.weight(.semibold))
                        Text("\(n.got)/\(n.total)").font(.system(size: 9, weight: .semibold)).monospacedDigit()
                    }
                    .glassText(category == c ? GameColor.amber : .white.opacity(0.75))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if category == c {
                            Capsule().fill(GameColor.amber.opacity(0.16))
                                .overlay(Capsule().strokeBorder(GameColor.amber.opacity(0.5), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "cat", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
            }
        }
        .padding(4)
        .gameCapsule(interactive: true)
    }

    private func row(_ a: AchievementDef) -> some View {
        let rec = store.records[a.id]
        let got = rec != nil
        let secret = a.isHidden && !got
        return HStack(spacing: 12) {
            GlassMedal(a: a, earned: got)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(LD(secret ? LS("？？？") : a.name)).font(.subheadline.weight(.bold)).glassText(got ? .white : .white.opacity(0.6))
                    Text(LD(a.tierName)).font(.caption2.weight(.heavy)).glassText(MedalStyle.color(a.tier))
                        .padding(.horizontal, 6).padding(.vertical, 1).gameCapsule()
                    if a.isHidden { Image(systemName: "eye.slash").font(.caption2).glassText(.white.opacity(0.5)) }
                }
                Text(LD(secret ? LS("隐藏成就。达成之后才知道是什么。") : a.text)).font(.caption).glassText(.white.opacity(got ? 0.8 : 0.55))
                    .fixedSize(horizontal: false, vertical: true)
                if let rec {
                    Text(LS("{0} · 总部{1} · 第 {2} 天 · {3}", rec.date.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN"))), world.country(rec.hq)?.name ?? rec.hq, rec.day, cfg.difficulty(rec.difficulty).name))
                        .font(.caption2).monospacedDigit().glassText(MedalStyle.color(a.tier).opacity(0.9))
                }
                if let r = a.reward, !secret { Text(LD(rewardText(r))).font(.caption2.weight(.semibold)).glassText(GameColor.purple) }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gamePanel(18, tint: got ? MedalStyle.color(a.tier) : nil)
        .opacity(got ? 1 : 0.85)
    }

    private func rewardText(_ r: String) -> String {
        if r == "title" { return LS("奖励：称号") }
        if r.hasPrefix("start:"), let o = cfg.expansion.startOption(String(r.dropFirst(6))) { return LS("奖励：开局选项「{0}」", o.name) }
        return ""
    }

    private var rewards: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("奖励只改开局和难度，不改数值强弱")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            ForEach(cfg.expansion.startOptions) { o in
                let on = store.has(o.from)
                HStack(spacing: 8) {
                    Image(systemName: on ? "checkmark.seal.fill" : "lock.fill").glassText(on ? GameColor.mint : .white.opacity(0.4))
                    Text(LS("{0}：{1}", o.name, o.text)).font(.caption).glassText(on ? .white : .white.opacity(0.5))
                }
            }
            HStack(spacing: 8) {
                Image(systemName: store.legendEarned ? "checkmark.seal.fill" : "lock.fill").glassText(store.legendEarned ? GameColor.coral : .white.opacity(0.4))
                Text(LS("噩梦难度：拿到任意一枚传说勋章后解锁")).font(.caption).glassText(store.legendEarned ? .white : .white.opacity(0.5))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
    }
}

/// 解锁时从顶上滑下来的勋章提示
struct MedalToast: View {
    let a: AchievementDef
    var body: some View {
        HStack(spacing: 12) {
            GlassMedal(a: a, earned: true, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(LS("成就解锁 · {0}", AchievementDef.categoryName(a.category))).font(.caption2.weight(.semibold)).glassText(MedalStyle.color(a.tier))
                Text(LD(a.name)).font(.headline).glassText()
                Text(LD(a.text)).font(.caption2).lineLimit(2).glassText(.white.opacity(0.75))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: 420)
        .gamePanel(22, tint: MedalStyle.color(a.tier))
        .auroraEdge(22, id: "medal:" + a.id)
        .padding(.horizontal, 16)
    }
}

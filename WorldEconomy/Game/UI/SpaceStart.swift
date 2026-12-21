import SwiftUI

// MARK: - 1.14 主界面的太空篇入口

/// 主界面上的太空篇小条：没解锁时告诉玩家怎么解锁
struct SpaceHomeStrip: View {
    let open: () -> Void
    var body: some View {
        let on = SpaceUnlock.unlocked
        return Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: on ? "airplane.departure" : "lock.fill").font(.subheadline.weight(.bold)).glassText(on ? GameColor.sky : .white.opacity(0.6))
                    .frame(width: 32, height: 32).gameGlass(Circle(), tint: on ? GameColor.sky : nil)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("太空篇")).font(.subheadline.weight(.bold)).glassText()
                    Text(on ? LS("已解锁 · 把地球货送上月球、金星、火星") : LS("建国以后赢下一局就能解锁")).font(.caption2).lineLimit(1).minimumScaleFactor(0.75).glassText(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.5))
            }
            .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.sky : nil, interactive: true)
    }
}

/// 开一局太空篇：挑难度和发射场
struct SpaceStartSheet: View {
    let start: (String, String) -> Void
    @State private var difficulty = "normal"
    @State private var site = "USA"
    @ObservedObject private var medals = AchievementStore.shared
    private let cfg = GameConfig.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    AnyView(SpaceStartIntro())
                    if SpaceUnlock.unlocked {
                        AnyView(SpaceDifficultyPicker(difficulty: $difficulty, medals: medals))
                        AnyView(SpaceSitePicker(site: $site))
                        AnyView(startButton)
                    } else {
                        AnyView(SpaceLockedCard())
                    }
                }
                .padding(16)
            }
            .navigationTitle(LS("太空篇"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var startButton: some View {
        Button { start(site, difficulty) } label: {
            Text(LS("点火，开始太空篇")).font(.headline).glassText()
                .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: GameColor.sky, interactive: true)
    }
}

struct SpaceStartIntro: View {
    var body: some View {
        let d = GameConfig.shared.space
        let p = Int(SpaceUnlock.prestige)
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("地球已经不够大了")).font(.title3.bold()).glassText()
            Text(LS("你的发射场就是总部。把地球货装进货舱，赶在发射窗口打开时送上月球、金星、火星和小行星带的星城。走私能省税，但轨道海关和太空巡逻舰会拦船。在星城建前哨，把太空资源运回地球。"))
                .font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Pill(text: LS("开局多 {0}", Money.format((d?.startCash ?? 0) + Double(p))), symbol: "banknote.fill", color: GameColor.mint)
                if p > 0 { Pill(text: LS("上一局声望 {0}", p), symbol: "star.fill", color: GameColor.amber) }
            }
        }
        .sheetCard(tint: GameColor.sky)
    }
}

struct SpaceLockedCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(LS("还没解锁"), systemImage: "lock.fill").font(.headline).glassText(GameColor.amber)
            Text(LS("在普通模式里建立自己的国家，然后赢下这一局，太空篇就会打开。分数越高，带进太空篇的声望越多。"))
                .font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard(tint: GameColor.amber)
    }
}

struct SpaceDifficultyPicker: View {
    @Binding var difficulty: String
    @ObservedObject var medals: AchievementStore
    var body: some View {
        let cfg = GameConfig.shared
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("难度")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(cfg.difficulties) { d in
                    SpaceDifficultyChip(name: LD(d.name), note: LS("{0} 座星城、{1} 颗星球", cfg.space?.winColonies[d.id] ?? 4, cfg.space?.winBodies?[d.id] ?? 1), open: medals.unlocked(d), on: difficulty == d.id) {
                        if medals.unlocked(d) { difficulty = d.id }
                    }
                }
            }
        }
        .sheetCard()
    }
}

struct SpaceDifficultyChip: View {
    let name: String
    let note: String
    let open: Bool
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    if !open { Image(systemName: "lock.fill").font(.caption2) }
                    Text(name).font(.subheadline.weight(.semibold))
                }
                Text(note).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .glassText(on ? GameColor.sky : .white.opacity(open ? 1 : 0.45))
            .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.sky : nil, interactive: true)
    }
}

struct SpaceSitePicker: View {
    @Binding var site: String
    var body: some View {
        let names = GameConfig.shared.space?.launchSites ?? [:]
        let ids: [String] = names.keys.filter { WorldData.shared.country($0) != nil }.sorted()
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("发射场（也是你的总部）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            ForEach(ids, id: \.self) { id in
                SpaceSiteRow(name: LD(names[id] ?? id), country: LD(WorldData.shared.country(id)?.name ?? id), on: site == id) { site = id }
            }
        }
        .sheetCard()
    }
}

struct SpaceSiteRow: View {
    let name: String
    let country: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").glassText(on ? GameColor.sky : .white.opacity(0.6))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.footnote.weight(.semibold)).glassText()
                    Text(country).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.sky : nil, interactive: true)
    }
}

import SwiftUI

// MARK: - 1.15 主界面的多重宇宙篇入口，和派货单

/// 主界面上的多重宇宙篇小条：没解锁时告诉玩家怎么解锁
struct RiftHomeStrip: View {
    let open: () -> Void
    var body: some View {
        let on = RiftUnlock.unlocked
        return Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: on ? "hourglass" : "lock.fill").font(.subheadline.weight(.bold)).glassText(on ? RiftColor.main : .white.opacity(0.6))
                    .frame(width: 32, height: 32).gameGlass(Circle(), tint: on ? RiftColor.main : nil)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("多重宇宙篇")).font(.subheadline.weight(.bold)).glassText()
                    Text(on ? LS("已解锁 · 禁酒年代、冷战年代、2080 年") : LS("赢下一局太空篇就能解锁")).font(.caption2).lineLimit(1).minimumScaleFactor(0.75).glassText(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.5))
            }
            .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? RiftColor.main : nil, interactive: true)
    }
}

/// 主界面上太空篇和多重宇宙篇的两条入口（太空篇解锁以后才露出多重宇宙篇）
struct ChapterHomeStrips: View {
    let ns: Namespace.ID
    let space: () -> Void
    let rift: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            SpaceHomeStrip(open: space).gameGlassID("space-strip", in: ns)
            if SpaceUnlock.unlocked { RiftHomeStrip(open: rift).gameGlassID("rift-strip", in: ns) }
        }
    }
}

/// 开一局多重宇宙篇：挑难度和总部
struct RiftStartSheet: View {
    let start: (String, String) -> Void
    @State private var difficulty = "normal"
    @State private var site = "USA"
    @ObservedObject private var medals = AchievementStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    AnyView(RiftStartIntro())
                    if RiftUnlock.unlocked {
                        AnyView(RiftDifficultyPicker(difficulty: $difficulty, medals: medals))
                        AnyView(RiftSitePicker(site: $site))
                        AnyView(startButton)
                    } else {
                        AnyView(RiftLockedCard())
                    }
                }
                .padding(16)
            }
            .navigationTitle(LS("多重宇宙篇"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var startButton: some View {
        Button { start(site, difficulty) } label: {
            Text(LS("打开裂隙，开始多重宇宙篇")).font(.headline).glassText()
                .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: RiftColor.main, interactive: true)
    }
}

struct RiftStartIntro: View {
    var body: some View {
        let d = GameConfig.shared.rift
        let p = Int(RiftUnlock.prestige)
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("灯塔找到了穿越的办法")).font(.title3.bold()).glassText()
            Text(LS("你的总部地下有一座裂隙站，能穿到禁酒年代、冷战年代和 2080 年。每个世界的货、航线和查走私的人都不一样。把 2080 年的超前货带回过去最赚钱，但悖论值会涨；时序署专门追穿越的人。在过去留下的布局，会在地球这一局里留下几处回响。"))
                .font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Pill(text: LS("开局多 {0}", Money.format((d?.startCash ?? 0) + Double(p))), symbol: "banknote.fill", color: GameColor.mint)
                if p > 0 { Pill(text: LS("上一局声望 {0}", p), symbol: "star.fill", color: GameColor.amber) }
            }
        }
        .sheetCard(tint: RiftColor.main)
    }
}

struct RiftLockedCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(LS("还没解锁"), systemImage: "lock.fill").font(.headline).glassText(GameColor.amber)
            Text(LS("赢下一局太空篇，多重宇宙篇就会打开。分数越高，带进来的声望越多。"))
                .font(.footnote).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard(tint: GameColor.amber)
    }
}

struct RiftDifficultyPicker: View {
    @Binding var difficulty: String
    @ObservedObject var medals: AchievementStore
    var body: some View {
        let cfg = GameConfig.shared
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("难度")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(cfg.difficulties) { d in
                    SpaceDifficultyChip(name: LD(d.name), note: LS("三个世界的锚点到 {0} 级", cfg.rift?.winLevel[d.id] ?? 2), open: medals.unlocked(d), on: difficulty == d.id) {
                        if medals.unlocked(d) { difficulty = d.id }
                    }
                }
            }
        }
        .sheetCard()
    }
}

struct RiftSitePicker: View {
    @Binding var site: String
    var body: some View {
        let ids: [String] = (GameConfig.shared.space?.launchSites ?? [:]).keys.filter { WorldData.shared.country($0) != nil }.sorted()
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("总部（裂隙站也在这里）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            ForEach(ids, id: \.self) { id in
                SpaceSiteRow(name: LD(WorldData.shared.country(id)?.name ?? id), country: LS("裂隙站"), on: site == id) { site = id }
            }
        }
        .sheetCard()
    }
}

// MARK: 派货单

struct RiftSendSheet: View {
    @ObservedObject var game: GameController
    @State private var world: String
    @State private var from: String
    @State private var good = ""
    @State private var dest = ""
    @State private var crates = 4
    @Environment(\.dismiss) private var dismiss

    /// start：空字符串，或者「世界.港口」
    init(game: GameController, start: String) {
        self.game = game
        let parts = start.split(separator: ".").map(String.init)
        let e = game.engine
        let firstAnchor = e?.rift?.anchors.first
        let w = parts.count == 2 ? parts[0] : (firstAnchor?.world ?? e?.riftDef?.worlds.first?.id ?? "")
        let f = parts.count == 2 ? parts[1] : (e?.anchors(in: w).first?.port ?? "")
        _world = State(initialValue: w)
        _from = State(initialValue: f)
        _crates = State(initialValue: max(1, e?.crateCapacity(w, f) ?? 4))
    }

    var body: some View {
        NavigationStack {
            AnyView(scroll)
                .navigationTitle(LS("派一趟货"))
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var scroll: some View {
            ScrollView {
                if let e = game.engine, let w = e.riftWorld(world) {
                    VStack(spacing: 12) {
                        AnyView(RiftOriginPicker(e: e, world: $world, from: $from))
                        AnyView(RiftCargoPicker(e: e, w: w, from: from, good: $good))
                        AnyView(RiftDestPicker(e: e, world: world, from: from, good: pickedGood(e, w), dest: $dest))
                        AnyView(RiftCratesCard(e: e, world: world, from: from, crates: $crates))
                        AnyView(quote(e, w))
                        AnyView(sendButton(e, w))
                    }
                    .padding(16)
                } else {
                    Text(LS("先去一个世界建锚点，再从锚点派货。")).font(.footnote).glassText(.white.opacity(0.75)).padding(.top, 60)
                }
            }
    }

    private func pickedGood(_ e: GameEngine, _ w: RiftWorldDef) -> String {
        if w.good(good) != nil { return good }
        return w.goods.first { $0.from.contains(from) }?.id ?? w.goods.first?.id ?? ""
    }

    /// 没选目的地时，挑一路平安时赚得最多的港口
    private func pickedDest(_ e: GameEngine, _ w: RiftWorldDef) -> RiftDest? {
        let g = pickedGood(e, w)
        let options = e.riftDestinations(world: world, from: from, good: g)
        if let m = options.first(where: { $0.id == dest }) { return m }
        let n = max(1, min(crates, e.crateCapacity(world, from)))
        return options.max { a, b in
            (e.riftQuote(world: world, from: from, toWorld: a.world, to: a.port, good: g, crates: n)?.net ?? 0)
                < (e.riftQuote(world: world, from: from, toWorld: b.world, to: b.port, good: g, crates: n)?.net ?? 0)
        }
    }

    private func quote(_ e: GameEngine, _ w: RiftWorldDef) -> some View {
        let g = pickedGood(e, w)
        let d = pickedDest(e, w)
        return RiftQuoteCard(e: e, world: world, from: from, toWorld: d?.world ?? world, to: d?.port ?? "", good: g, crates: min(crates, max(1, e.crateCapacity(world, from))))
    }

    private func sendButton(_ e: GameEngine, _ w: RiftWorldDef) -> some View {
        let g = pickedGood(e, w)
        let d = pickedDest(e, w)
        let n = min(crates, max(1, e.crateCapacity(world, from)))
        let reason = d.map { e.canSendRun(world: world, from: from, toWorld: $0.world, to: $0.port, good: g, crates: n) } ?? LS("没有能去的港口")
        return VStack(spacing: 6) {
            Button {
                if let reason { game.showToast(reason); return }
                guard let d else { return }
                let (wid, f, n) = (world, from, min(crates, max(1, e.crateCapacity(world, from))))
                game.act { _ = $0.sendRun(world: wid, from: f, toWorld: d.world, to: d.port, good: g, crates: n) }
                dismiss()
            } label: {
                Text(LS("发货")).font(.headline).glassText()
                    .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: reason == nil ? GameColor.mint : nil, interactive: true)
            if let reason { Text(LD(reason)).font(.caption).glassText(GameColor.amber) }
        }
    }
}

struct RiftOriginPicker: View {
    let e: GameEngine
    @Binding var world: String
    @Binding var from: String
    var body: some View {
        let anchors = e.rift?.anchors ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("从哪个锚点出发")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(anchors) { a in
                    RiftChip(title: e.riftWorld(a.world)?.port(a.port)?.name ?? a.port,
                             note: LS("{0} · {1} 级", LD(e.riftWorld(a.world)?.name ?? ""), a.level),
                             on: world == a.world && from == a.port) { world = a.world; from = a.port }
                }
            }
        }
        .sheetCard()
    }
}

struct RiftCargoPicker: View {
    let e: GameEngine
    let w: RiftWorldDef
    let from: String
    @Binding var good: String
    var body: some View {
        let picked = w.good(good) != nil ? good : (w.goods.first { $0.from.contains(from) }?.id ?? w.goods.first?.id ?? "")
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("货（在这里原产的更便宜）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(w.goods) { g in
                    RiftChip(title: LD(g.name), note: note(g), on: picked == g.id) { good = g.id }
                }
            }
        }
        .sheetCard()
    }

    private func note(_ g: RiftGoodDef) -> String {
        let price = LS("一箱 {0}", Money.format(e.riftBuyPrice(w, g, at: from)))
        return g.future == true ? LS("{0} · 超前货", price) : price
    }
}

struct RiftDestPicker: View {
    let e: GameEngine
    let world: String
    let from: String
    let good: String
    @Binding var dest: String
    var body: some View {
        let options = e.riftDestinations(world: world, from: from, good: good)
        let g = e.riftWorld(world)?.good(good)
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("送到哪里（没选就挑最赚钱的）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(options) { o in
                    RiftChip(title: e.riftWorld(o.world)?.port(o.port)?.name ?? o.port, note: note(o, g), on: dest == o.id) { dest = o.id }
                }
            }
        }
        .sheetCard()
    }

    private func note(_ o: RiftDest, _ g: RiftGoodDef?) -> String {
        let mult = g.map { e.riftSaleMult($0, from: world, toWorld: o.world, to: o.port) } ?? 1
        let m = "×" + String(format: "%.1f", mult)
        return o.world == world ? m : LS("{0} · {1}", LD(e.riftWorld(o.world)?.name ?? ""), m)
    }
}

struct RiftCratesCard: View {
    let e: GameEngine
    let world: String
    let from: String
    @Binding var crates: Int
    var body: some View {
        let cap = max(1, e.crateCapacity(world, from))
        return Stepper(value: $crates, in: 1...cap) {
            Text(LS("箱数：{0} / {1}", min(crates, cap), cap)).font(.subheadline.weight(.semibold)).glassText()
        }
        .tint(GameColor.mint)
        .sheetCard()
    }
}

struct RiftQuoteCard: View {
    let e: GameEngine
    let world: String
    let from: String
    let toWorld: String
    let to: String
    let good: String
    let crates: Int
    var body: some View {
        let q = e.riftQuote(world: world, from: from, toWorld: toWorld, to: to, good: good, crates: crates)
        let risk = e.riftWorld(world).map { e.riftInterceptChance($0, toWorld: toWorld, to: to) } ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("这一趟"), symbol: "doc.text.fill", color: RiftColor.main, trailing: LS("{0} 天到", q?.days ?? 0))
            QuoteLine(label: LS("进货"), value: -(q?.buy ?? 0))
            QuoteLine(label: LS("到港卖价"), value: q?.sale ?? 0)
            if q?.smuggle == false { QuoteLine(label: LS("税"), value: -(q?.tax ?? 0)) }
            GlassDivider()
            QuoteLine(label: LS("一路平安能赚"), value: q?.net ?? 0, bold: true)
            if q?.smuggle == true {
                Text(LS("这批是违禁品，只能走私：被查住的机会约 {0}%", Int((risk * 100).rounded()))).font(.caption).glassText(RiftColor.heat(risk * 150))
            }
            if let p = q?.paradox, p > 0 {
                Text(LS("超前货：悖论值会涨 {0}", Int(p.rounded()))).font(.caption).glassText(RiftColor.main)
            }
        }
        .sheetCard(tint: RiftColor.main)
    }
}

struct RiftChip: View {
    let title: String
    let note: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(note).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .glassText(on ? RiftColor.main : .white)
            .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? RiftColor.main : nil, interactive: true)
    }
}

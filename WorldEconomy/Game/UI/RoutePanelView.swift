import SwiftUI

// MARK: - 1.9 点航线弹出的面板

struct RoutePanel: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let route: RouteState
    let open: (GameSheet) -> Void
    @State private var closing = false
    @State private var working = false

    var body: some View {
        let e = engine, r = route
        let g = e.cfg.good(r.goodID)
        let est = e.estimate(for: r)
        let tint: Color = r.smuggling ? GameColor.purple : GameColor.mode(r.mode)
        let spectator = e.state.isSpectator
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: r.mode.symbol).font(.subheadline.weight(.bold)).glassText(tint)
                    .frame(width: 36, height: 36).gameGlass(Circle(), tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(LD(e.name(r.origin))) → \(LD(e.name(r.dest)))").font(.headline).lineLimit(1).glassText()
                    Text(LS("{0} {1} · {2} · {3} 公里{4}", g?.emoji ?? "", g?.name ?? r.goodID, r.mode.name, Int(r.lengthKm), r.smuggling ? LS(" · 走私") : ""))
                        .font(.caption).lineLimit(1).glassText(.white.opacity(0.7))
                }
                Spacer(minLength: 4)
                GlassIconButton(symbol: "xmark", size: 30) { game.selectedRoute = nil }
            }
            HStack(spacing: 0) {
                stat(LS("送达"), LS("{0} 趟", r.trips))
                stat(LS("累计利润"), Money.format(r.profit), r.profit >= 0 ? GameColor.mint : GameColor.coral)
                stat(LS("预计每天"), est.map { Money.format($0.perDay) } ?? "-")
                stat(r.smuggling ? LS("被查扣") : LS("关税"), r.smuggling ? "\(Int((est?.seizure ?? 0) * 100))%" : "\(Int((est?.tariffRate ?? 0) * 100))%",
                     r.smuggling ? GameColor.purple : .white)
            }
            if let last = r.lastResult {
                Text(LD(r.needsReroute ? LS("正在改道…") : last)).font(.caption).lineLimit(2).glassText(.white.opacity(0.75))
            }
            if spectator {
                Text(LS("旁观模式里航线由 AI 来管，你可以看，不能改")).font(.caption).glassText(GameColor.amber)
            } else {
                GlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        action(LS("调整"), "slider.horizontal.3", GameColor.mint) { open(.editRoute(r.id)) }
                        action(LS("掉头"), "arrow.left.arrow.right", GameColor.sky, disabled: e.canReverseRoute(r.id) != nil) {
                            Task {
                                working = true
                                if let err = await game.reverseRoute(r.id) { game.showToast(err) } else { game.showToast(LS("掉头了：从{0}发往{1}", LD(e.name(r.dest)), LD(e.name(r.origin)))) }
                                working = false
                            }
                        }
                        if e.smugglingAllowed || r.smuggling {
                            action(r.smuggling ? LS("改合规") : LS("改走私"), r.smuggling ? "checkmark.shield" : "eye.slash", GameColor.purple,
                                   disabled: e.canEditRoute(r.id, origin: r.origin, dest: r.dest, mode: r.mode, goodID: r.goodID, smuggling: !r.smuggling) != nil) {
                                game.act { $0.setSmuggling(r.id, !r.smuggling) }
                            }
                        }
                        action(LS("关闭"), "trash", GameColor.coral) { closing = true }
                    }
                }
                if let why = e.canReverseRoute(r.id), why != LS("没有改动") {
                    Text(LS("掉头：{0}", why)).font(.caption2).glassText(.white.opacity(0.55))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 520)
        .gamePanel(26, tint: tint.opacity(0.25))
        .overlay { if working { ProgressView().tint(.white) } }
        .confirmationDialog(LS("关闭这条航线？"), isPresented: $closing, titleVisibility: .visible) {
            Button(LS("关闭航线"), role: .destructive) {
                game.act { $0.closeRoute(r.id) }
                game.selectedRoute = nil
            }
        } message: {
            Text(LS("会收回开通费的 30%。"))
        }
    }

    private func stat(_ l: String, _ v: String, _ c: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LD(l)).font(.caption2).glassText(.white.opacity(0.6))
            Text(LD(v)).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func action(_ title: String, _ symbol: String, _ tint: Color, disabled: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.subheadline.weight(.bold))
                Text(LD(title)).font(.caption2.weight(.semibold)).lineLimit(1)
            }
            .glassText(tint)
            .frame(maxWidth: .infinity).frame(height: 50)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(GlassPressStyle())
        .gamePanel(16, tint: tint.opacity(0.3), interactive: true)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }
}

// MARK: - 1.9 AI 代管

struct AutoManageSheet: View {
    @ObservedObject var game: GameController

    var body: some View {
        ScrollView {
            if let e = game.engine {
                let a = e.autoManage
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        SheetTitle(title: LS("AI 代管"), subtitle: a.on ? LS("AI 正在替你打理，已经代管 {0} 天", a.days) : LS("把集团交给 AI 打理一阵，随时接回来"))
                        Button { game.setAutoManage(!a.on) } label: {
                            Label(LD(a.on ? LS("接管：我自己来") : LS("交给 AI")), systemImage: a.on ? "hand.raised.fill" : "cpu.fill")
                                .font(.headline).glassText(a.on ? GameColor.amber : GameColor.mint)
                                .frame(maxWidth: .infinity).padding(.vertical, 14).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: a.on ? GameColor.amber : GameColor.mint, interactive: true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(LS("AI 管哪些事")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
                            ForEach(AutoManage.areas) { area in
                                Toggle(isOn: Binding(get: { a.scope.contains(area.id) }, set: { game.setAutoScope(area.id, $0) })) {
                                    HStack(spacing: 10) {
                                        Image(systemName: area.symbol).font(.subheadline).glassText(GameColor.mint).frame(width: 26)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(LD(area.name)).font(.subheadline.weight(.semibold)).glassText()
                                            Text(LD(area.detail)).font(.caption2).glassText(.white.opacity(0.65))
                                        }
                                    }
                                }
                                .tint(GameColor.mint)
                                .padding(.vertical, 4)
                                if area.id != AutoManage.areas.last?.id { GlassDivider() }
                            }
                        }
                        .sheetCard()

                        VStack(alignment: .leading, spacing: 6) {
                            Label(LS("没勾的事还是你来做：比如不勾「事件抉择」，事件卡照样弹给你。"), systemImage: "info.circle")
                            Label(LS("AI 代管时，你照样可以自己开航线、点航线调整、看所有面板。"), systemImage: "hand.tap")
                            Label(LS("代管期间达成的成就不算，结算时会写明代管了几天。"), systemImage: "medal")
                        }
                        .font(.caption).glassText(.white.opacity(0.75))
                        .sheetCard()
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }
}

/// HUD 上的代管横幅
struct AutoManageBanner: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let open: (GameSheet) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu.fill").font(.caption.weight(.bold)).glassText(GameColor.mint)
                .symbolEffect(.pulse, options: .repeating)
            Button { open(.autoManage) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(LS("AI 代管中 · {0} 天", engine.autoManage.days)).font(.caption.weight(.bold)).glassText(GameColor.mint)
                    Text(LS("管 {0} 类事 · 点这里调整", engine.autoManage.scope.count)).font(.caption2).glassText(.white.opacity(0.7))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
            Spacer(minLength: 4)
            Button { game.setAutoManage(false) } label: {
                Text(LS("接管")).font(.caption.weight(.heavy)).glassText(GameColor.amber)
                    .padding(.horizontal, 12).frame(height: 28).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: GameColor.amber, interactive: true)
        }
        .padding(.leading, 12).padding(.trailing, 5).padding(.vertical, 5)
        .frame(maxWidth: 520)
        .gameCapsule(tint: GameColor.mint)
    }
}

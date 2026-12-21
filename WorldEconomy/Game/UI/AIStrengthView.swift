import SwiftUI

// MARK: - 1.9 AI 强度面板
// 在商战页和旁观的干预页里都能看到。旁观时随时调、马上生效；
// 普通模式里调高随意，调低（或开动态平衡）会提醒这一局不再上排行榜。

struct AIStrengthCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var confirm: PendingTune?

    struct PendingTune: Identifiable {
        let id = UUID()
        let text: String
        let apply: (inout GameEngine) -> Void
    }

    static func color(_ level: Int) -> Color {
        switch level {
        case 1: return GameColor.mint
        case 2: return GameColor.sky
        case 3: return GameColor.amber
        case 4: return GameColor.coral
        default: return GameColor.purple
        }
    }

    private var alive: [RivalGroup] { e.rivals.filter { $0.relation == .rival || $0.relation == .allied } }
    private var spectator: Bool { e.state.isSpectator }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("AI 强度"), symbol: "dial.medium.fill", color: GameColor.purple,
                       trailing: spectator ? LS("随时调，马上生效") : nil)
            Text(LD(spectator
                 ? LS("每个集团都可以单独调。想看一边倒的碾压，还是势均力敌的拉锯，都由你定。")
                 : LS("对手越强，赚得越快、扩张越猛，也越会挑领头的打。调高随时可以；调低或开动态平衡，这一局就不上排行榜、不拿勋章。")))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)

            if !alive.isEmpty {
                row(title: LS("全部对手"), color: .white, current: commonLevel, symbol: "person.3.fill") { lv in
                    request(lowering: alive.contains { e.rivalLevel($0) > lv }, text: LS("把所有对手调成「{0}」", name(lv))) { $0.setAllRivalLevels(lv) }
                }
                GlassDivider()
            }
            ForEach(alive) { r in
                row(title: LD(r.name), color: RivalsPane.color(r.color), current: e.rivalLevel(r), symbol: nil, trend: r.trend) { lv in
                    request(lowering: lv < e.rivalLevel(r), text: LS("把{0}调成「{1}」", r.name, name(lv))) { $0.setRivalLevel(r.id, lv) }
                }
            }
            if spectator {
                row(title: LS("暗流（灯塔）"), color: GameColor.amber, current: e.pilotLevel, symbol: "eye.fill", trend: e.state.pilotTrend) { lv in
                    game.tune { $0.setPilotLevel(lv) }
                }
            }
            GlassDivider()
            Button {
                let on = !e.rubberBandOn
                request(lowering: on, text: LS("开启动态平衡")) { $0.setRubberBand(on) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: e.rubberBandOn ? "scalemass.fill" : "scalemass").font(.subheadline.weight(.bold))
                        .glassText(e.rubberBandOn ? GameColor.mint : .white.opacity(0.7))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LS("动态平衡")).font(.footnote.weight(.semibold)).glassText()
                        Text(LS("落后的跑得快一点，领头的慢一点，比赛更胶着")).font(.caption2).glassText(.white.opacity(0.7))
                    }
                    Spacer()
                    Text(LD(e.rubberBandOn ? LS("开") : LS("关"))).font(.caption.weight(.bold)).glassText(e.rubberBandOn ? GameColor.mint : .white.opacity(0.6))
                        .padding(.horizontal, 10).padding(.vertical, 4).gameCapsule(tint: e.rubberBandOn ? GameColor.mint : nil)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
            if let lead = e.leaderName {
                Label(LS("现在领头：{0}", lead), systemImage: "flag.checkered").font(.caption2.weight(.semibold)).glassText(GameColor.amber)
            }
        }
        .empireCard(tint: GameColor.purple.opacity(0.5))
        .confirmationDialog(confirm?.text ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            if let c = confirm {
                Button(LS("照样调")) { game.tune(c.apply); confirm = nil }
                Button(LS("算了"), role: .cancel) { confirm = nil }
            }
        } message: {
            Text(LS("调低对手会让这一局不再上排行榜，也拿不到勋章。"))
        }
    }

    private var commonLevel: Int? {
        let s = Set(alive.map { e.rivalLevel($0) })
        return s.count == 1 ? s.first : nil
    }

    private func name(_ lv: Int) -> String { e.aiDef?.level(lv).name ?? "\(lv)" }

    private func request(lowering: Bool, text: String, _ f: @escaping (inout GameEngine) -> Void) {
        if !spectator && lowering && e.state.aiLowered != true {
            confirm = PendingTune(text: text, apply: f)
        } else {
            game.tune(f)
        }
    }

    private func row(title: String, color: Color, current: Int?, symbol: String?, trend: Double? = nil, pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.caption2.weight(.bold)).glassText(color) }
                else { Circle().fill(color).frame(width: 7, height: 7) }
                Text(LD(title)).font(.footnote.weight(.semibold)).lineLimit(1).glassText()
                if let trend, abs(trend) >= 0.05 {
                    Label("\(trend > 0 ? "+" : "")\(Int(trend * 100))%", systemImage: trend > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption2.weight(.bold)).glassText(trend > 0 ? GameColor.mint : GameColor.coral)
                }
                Spacer()
                if let c = current, let lv = e.aiDef?.level(c) {
                    Text(LD(lv.note)).font(.caption2).lineLimit(1).minimumScaleFactor(0.7).glassText(.white.opacity(0.6))
                }
            }
            HStack(spacing: 4) {
                ForEach(e.aiLevels) { lv in
                    let on = current == lv.level
                    let tint = Self.color(lv.level)
                    Button { if !on { pick(lv.level) } } label: {
                        VStack(spacing: 1) {
                            Image(systemName: lv.symbol).font(.system(size: 12, weight: .bold))
                            Text(LD(lv.name)).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .glassText(on ? tint : .white.opacity(0.7))
                        .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: on ? tint : nil, interactive: true)
                }
            }
        }
    }
}

/// 新游戏界面里选对手强度
struct AIStartPicker: View {
    @Binding var level: Int          // 0 = 跟难度走
    @Binding var pilot: Int
    @Binding var rubber: Bool
    let spectator: Bool
    private let cfg = GameConfig.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LD(spectator ? LS("各集团的强度") : LS("对手强度"))).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7)).padding(.top, 4)
            chips(selection: $level, includeAuto: true)
            if spectator {
                Text(LS("暗流 AI 的强度")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
                chips(selection: $pilot, includeAuto: false)
            }
            Button { rubber.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: rubber ? "checkmark.circle.fill" : "circle").glassText(rubber ? GameColor.mint : .white.opacity(0.6))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LS("动态平衡")).font(.footnote.weight(.semibold)).glassText()
                        Text(LD(spectator ? LS("让比赛更胶着，玩的时候也能随时开关") : LS("会帮落后的一方，这一局不上排行榜"))).font(.caption2).glassText(.white.opacity(0.7))
                    }
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: rubber ? GameColor.mint : nil, interactive: true)
            Text(LD(spectator ? LS("开局后在「干预」或「帝国 › 商战」里随时能调。") : LS("开局后在「帝国 › 商战」里还能调。比难度默认低，这一局就不上排行榜。")))
                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chips(selection: Binding<Int>, includeAuto: Bool) -> some View {
        let levels = cfg.aiLevels?.levels ?? []
        return HStack(spacing: 4) {
            if includeAuto {
                chip(LS("跟难度"), "slider.horizontal.3", on: selection.wrappedValue == 0, tint: .white) { selection.wrappedValue = 0 }
            }
            ForEach(levels) { lv in
                chip(lv.name, lv.symbol, on: selection.wrappedValue == lv.level, tint: AIStrengthCard.color(lv.level)) { selection.wrappedValue = lv.level }
            }
        }
    }

    private func chip(_ title: String, _ symbol: String, on: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                Text(LD(title)).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .glassText(on ? tint : .white.opacity(0.7))
            .frame(maxWidth: .infinity).padding(.vertical, 7).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? tint : nil, interactive: true)
    }
}

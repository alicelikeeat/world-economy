import SwiftUI

// MARK: - 1.21 全屏事件：要你决定的事占满整个屏幕
// 背后的地图虚化变暗，大字标题，两个大玻璃球（点一下，或者整排往左、往右滑）选前两个选项，
// 其余选项和「交给 AI 决定」在下面。屏幕四边的流光只亮一次。
// 发热：事件开着时时间是停的，地图不动，背后的模糊不用重算；省电档用纯色压暗，不做模糊。

struct CinematicEvent: View {
    let pending: PendingEvent
    let engine: GameEngine
    let onChoose: (Int?) -> Void
    let onConcept: (String) -> Void
    @State private var drag: CGFloat = 0
    @State private var shown = false

    private var isGov: Bool { pending.government == true }
    private var accent: Color { isGov ? GameColor.coral : GameColor.amber }
    private var orbTints: [Color] { [GameColor.amber, GameColor.sky] }

    var body: some View {
        ZStack {
            AnyView(backdrop)
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 18) {
                        Spacer(minLength: geo.size.height > geo.size.width ? 30 : 6)
                        AnyView(header)
                        AnyView(orbRow(width: geo.size.width))
                        AnyView(extraChoices)
                        Spacer(minLength: 20)
                    }
                    .frame(minHeight: geo.size.height)
                    .padding(.horizontal, 22)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.96)
        }
        .onAppear {
            if GlassMotion.rich { withAnimation(GlassMotion.spring) { shown = true } } else { shown = true }
        }
    }

    // MARK: 背景：虚化压暗的地图，四边亮一圈流光（只亮一次）

    private var backdrop: some View {
        ZStack {
            if GlassBudget.drawn {
                Color.black.opacity(0.78)
            } else {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.45)
            }
        }
        .ignoresSafeArea()
        .overlay {
            Color.clear
                .auroraEdge(54, id: "event:" + pending.eventID)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    // MARK: 标题和正文

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: pending.symbol ?? icon).font(.system(size: 26, weight: .bold)).glassText(accent)
                .frame(width: 66, height: 66)
                .gameGlass(Circle(), tint: accent)
                .shadow(color: accent.opacity(0.4), radius: 16)
            if isGov {
                Label(LS("当地政府"), systemImage: "building.columns").font(.caption.weight(.bold))
                    .glassText(GameColor.coral)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .gameCapsule(tint: GameColor.coral)
            }
            Text(LD(pending.title)).font(.system(size: 32, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
                .glassText()
            Text(LD(pending.text)).font(.callout).lineSpacing(4).multilineTextAlignment(.center)
                .glassText(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
            if let cid = pending.concept, let c = Concept.with(id: cid) {
                Button { onConcept(cid) } label: {
                    HStack(spacing: 6) {
                        Text(LD(c.emoji))
                        Text(LS("经济学小卡：{0}", c.term)).font(.caption.weight(.semibold)).glassText()
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: .cyan, interactive: true)
            }
        }
    }

    // MARK: 两个大玻璃球

    private func orbRow(width: CGFloat) -> some View {
        let choices = pending.choices
        let side = min(168, (min(width, 560) - 44 - 18) / 2)
        return VStack(spacing: 8) {
            if choices.isEmpty {
                AnyView(orb(title: LS("知道了"), hint: nil, blocked: nil, tint: GameColor.mint, side: side) { onChoose(nil) })
            } else {
                HStack(spacing: 18) {
                    ForEach(0..<min(2, choices.count), id: \.self) { i in
                        let c = choices[i]
                        AnyView(orb(title: c.label, hint: c.hint, blocked: engine.choiceBlockReason(c, in: pending),
                                    tint: orbTints[i], side: side) { onChoose(i) })
                            .scaleEffect(highlight(i) ? 1.06 : 1)
                            .opacity(dimmed(i) ? 0.55 : 1)
                    }
                }
                .offset(x: drag * 0.35)
                .simultaneousGesture(DragGesture(minimumDistance: 18)
                    .onChanged { drag = $0.translation.width }
                    .onEnded { v in
                        let pick: Int? = v.translation.width < -90 ? 0 : (v.translation.width > 90 && choices.count > 1 ? 1 : nil)
                        withAnimation(GlassMotion.spring) { drag = 0 }
                        if let pick, engine.choiceBlockReason(choices[pick], in: pending) == nil {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onChoose(pick)
                        }
                    })
                if choices.count > 1 {
                    HStack {
                        Label(LS("往左滑"), systemImage: "chevron.left").labelStyle(.titleAndIcon)
                        Spacer()
                        HStack(spacing: 3) { Text(LS("往右滑")); Image(systemName: "chevron.right") }
                    }
                    .font(.caption.weight(.bold))
                    .glassText(.white.opacity(0.55))
                    .padding(.horizontal, 30)
                }
            }
        }
    }

    private func highlight(_ i: Int) -> Bool { (i == 0 && drag < -40) || (i == 1 && drag > 40) }
    private func dimmed(_ i: Int) -> Bool { (i == 0 && drag > 40) || (i == 1 && drag < -40) }

    private func orb(title: String, hint: String?, blocked: String?, tint: Color, side: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                if blocked != nil { Image(systemName: "lock.fill").font(.caption.weight(.bold)) }
                Text(LD(title)).font(.system(size: 18, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
                if let blocked {
                    Text(LD(blocked)).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).lineLimit(3)
                        .minimumScaleFactor(0.7).foregroundStyle(GameColor.coral)
                } else if let hint {
                    Text(LD(hint)).font(.caption2).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.7)
                        .opacity(0.8)
                }
            }
            .glassText(blocked == nil ? .white : .white.opacity(0.5))
            .padding(side * 0.14)
            .frame(width: side, height: side)
            .contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .disabled(blocked != nil)
        .gameGlass(Circle(), tint: blocked == nil ? tint : nil, interactive: blocked == nil)
        .shadow(color: (blocked == nil ? tint : .clear).opacity(0.35), radius: 18)
        .accessibilityHint(blocked ?? hint ?? "")
    }

    // MARK: 其余选项和「交给 AI 决定」

    private var extraChoices: some View {
        let choices = pending.choices
        return VStack(spacing: 10) {
            if choices.count > 2 {
                ForEach(2..<choices.count, id: \.self) { i in
                    let c = choices[i]
                    let blocked = engine.choiceBlockReason(c, in: pending)
                    Button { onChoose(i) } label: {
                        VStack(spacing: 2) {
                            Text(LD(c.label)).font(.subheadline.weight(.bold))
                            if let blocked { Text(LD(blocked)).font(.caption2.weight(.semibold)).foregroundStyle(GameColor.coral) }
                            else if let h = c.hint { Text(LD(h)).font(.caption2).opacity(0.75).lineLimit(2) }
                        }
                        .multilineTextAlignment(.center)
                        .glassText(blocked == nil ? GameColor.purple : .white.opacity(0.5))
                        .frame(maxWidth: .infinity).padding(.vertical, 11).padding(.horizontal, 14)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .disabled(blocked != nil)
                    .gameCapsule(tint: blocked == nil ? GameColor.purple : nil, interactive: blocked == nil)
                }
            }
            if !choices.isEmpty {
                Button {
                    let ok = choices.indices.filter { engine.choiceBlockReason(choices[$0], in: pending) == nil }
                    onChoose(engine.autoNationChoice(pending) ?? ok.randomElement())
                } label: {
                    Label(LS("交给 AI 决定"), systemImage: "cpu").font(.footnote.weight(.semibold)).glassText(.white.opacity(0.85))
                        .padding(.horizontal, 18).padding(.vertical, 9).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(interactive: true)
            }
        }
    }

    private var icon: String {
        switch pending.concept {
        case "chokepoint": return "ferry"
        case "fx": return "dollarsign.arrow.circlepath"
        case "tariff": return "building.columns"
        case "multiplier": return "chart.line.downtrend.xyaxis"
        case "comparative": return "hand.raised.fingers.spread"
        case "sanctions": return "shield.lefthalf.filled"
        case "institutions": return "envelope.badge"
        default: return "exclamationmark.bubble"
        }
    }
}

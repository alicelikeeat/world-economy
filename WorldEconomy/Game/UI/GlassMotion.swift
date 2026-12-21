import SwiftUI

// MARK: - 1.20 玻璃互动和动画
// 手法参考流畅的 AI 助手界面：柔和的渐变流光、弹簧曲线、模糊里浮现。只借鉴手法，图形和颜色都是《暗流》自己的。
// 原则：动画只在有事发生时播一次（出现、点按、换页），不常驻；省电档和挂机时退回最简单的淡入淡出。

enum GlassMotion {
    /// 主要的弹簧：快、柔、轻微回弹
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.78)
    /// 换页用的弹簧，稍微慢一点，玻璃像液体一样流过去
    static let flow = Animation.spring(response: 0.46, dampingFraction: 0.82)
    /// 流光的四种颜色（天蓝、紫、珊瑚粉、琥珀），都是游戏里已有的颜色
    static let aurora: [Color] = [GameColor.sky, GameColor.purple, Color(red: 1.0, green: 0.55, blue: 0.75), GameColor.amber, GameColor.sky]

    /// 现在能不能放丰富的动画（省电档、低电量、手机热了都不放）
    @MainActor static var rich: Bool { EnergyMonitor.shared.effective.richMotion }
}

// MARK: 流光边：出现时沿着边绕一圈的柔和渐变光，然后淡掉

struct AuroraEdge: ViewModifier {
    var radius: CGFloat
    /// 同一个 id 只绕一圈：界面刷新时视图会被重建，不能每次都重播
    var id: String
    @State private var turn: Double = 0
    @State private var glow: Double = 0
    @MainActor private static var played: [String] = []

    func body(content: Content) -> some View {
        content.overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(AngularGradient(colors: GlassMotion.aurora, center: .center, angle: .degrees(turn)), lineWidth: 1.6)
                .opacity(glow)
                .allowsHitTesting(false)
        }
        .onAppear(perform: play)
    }

    private func play() {
        guard GlassMotion.rich, !Self.played.contains(id) else { return }
        Self.played.append(id)
        if Self.played.count > 40 { Self.played.removeFirst(Self.played.count - 40) }
        turn = 0
        glow = 0
        withAnimation(.easeOut(duration: 0.25)) { glow = 0.95 }
        withAnimation(.easeInOut(duration: 1.6)) { turn = 360 }
        withAnimation(.easeIn(duration: 0.6).delay(1.4)) { glow = 0 }
    }
}

// MARK: 进场：从轻微的模糊里浮现、略微放大到原尺寸

struct GlassEntrance: ViewModifier {
    var delay: Double = 0
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.96, anchor: .top)
            .offset(y: shown ? 0 : 10)
            .onAppear {
                guard !shown else { return }
                if GlassMotion.rich {
                    withAnimation(GlassMotion.spring.delay(delay)) { shown = true }
                } else {
                    shown = true
                }
            }
    }
}

// MARK: 思考中的流光文字（规划航线、AI 在想的时候）

struct ShimmerText: View {
    let text: String
    var tint: Color = .white
    @State private var phase: CGFloat = -1

    var body: some View {
        Text(LD(text))
            .foregroundStyle(tint.opacity(0.55))
            .overlay {
                LinearGradient(colors: [.clear, GameColor.sky, GameColor.purple, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 90)
                    .offset(x: phase * 160)
                    .mask(Text(LD(text)))
                    .allowsHitTesting(false)
            }
            .onAppear {
                guard GlassMotion.rich else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

extension View {
    /// 出现时沿着边绕一圈的流光（trigger 变了再绕一圈）
    func auroraEdge(_ radius: CGFloat = 24, id: String) -> some View { modifier(AuroraEdge(radius: radius, id: id)) }
    /// 从轻微的模糊里浮现；delay 用来让一组卡片依次出现
    func glassEntrance(_ delay: Double = 0) -> some View { modifier(GlassEntrance(delay: delay)) }
}

// MARK: 玻璃页签：选中的那块玻璃像液体一样流到新的页签上

struct GlassTabs<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    let symbol: (T) -> String
    var tint: Color = GameColor.mint
    @Namespace private var ns

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(items) { t in
                    AnyView(tab(t))
                }
            }
            .padding(4)
        }
        .gameCapsule()
    }

    private func tab(_ t: T) -> some View {
        let on = t == selection
        return Button {
            if GlassMotion.rich { withAnimation(GlassMotion.flow) { selection = t } } else { selection = t }
        } label: {
            Label(title(t), systemImage: symbol(t)).font(.caption.weight(.semibold)).lineLimit(1)
                .glassText(on ? tint : .white.opacity(0.75))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background {
                    if on {
                        Capsule().fill(tint.opacity(0.18))
                            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.55), tint.opacity(0.35), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                            .matchedGeometryEffect(id: "sel", in: ns)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
    }
}

// MARK: 按压：轻轻缩一下再弹回来

struct GlassPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.26, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

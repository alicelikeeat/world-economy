import SwiftUI
import UIKit

// MARK: - 游戏里的 Liquid Glass 工具
// iOS 26 上用原生 glassEffect、GlassEffectContainer 和 glassEffectID（面板之间像液体一样变形过渡），
// 旧系统回退成磨砂材质。

enum GameColor {
    static let mint = Color(red: 0.37, green: 0.95, blue: 0.76)
    static let amber = Color(red: 1.0, green: 0.82, blue: 0.40)
    static let coral = Color(red: 1.0, green: 0.42, blue: 0.36)
    static let purple = Color(red: 0.76, green: 0.61, blue: 1.0)
    static let sky = Color(red: 0.45, green: 0.78, blue: 1.0)     // 陆运

    static func mode(_ m: TransportMode) -> Color {
        switch m {
        case .sea: return mint
        case .air: return amber
        case .land: return sky
        }
    }

    static func alert(_ a: Double) -> Color { a >= 80 ? coral : a >= 40 ? amber : mint }
}

extension View {
    /// 任意形状的玻璃（不撑满宽度）
    /// 1.20.1：包成一个修饰器，调用处的界面类型只多一层，不会因为省电档的分支变深（类型太深会在真机上栈溢出闪退）
    func gameGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GameGlassModifier(shape: shape, tint: tint, interactive: interactive))
    }

    func gameCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        gameGlass(Capsule(), tint: tint, interactive: interactive)
    }

    func gamePanel(_ radius: CGFloat = 24, tint: Color? = nil, interactive: Bool = false) -> some View {
        gameGlass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive)
    }

    /// 给玻璃元素一个身份，同一个 GlassGroup 里出现、消失时会和相邻玻璃融合变形
    @ViewBuilder
    func gameGlassID(_ id: String, in ns: Namespace.ID) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffectID(id, in: ns)
        } else {
            self
        }
        #else
        self
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static func makeGlass(tint: Color?, interactive: Bool) -> Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint.opacity(0.28)) }
        if interactive { g = g.interactive() }
        return g
    }
    #endif
}

struct GameGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if GlassBudget.drawn {
            // 1.20.1：省电档画出来的玻璃——深色半透明底、带颜色、顶部一道高光、一圈亮边，不做实时模糊
            content.background(DrawnGlass(shape: shape, tint: tint))
        } else {
            live(content)
        }
    }

    @ViewBuilder
    private func live(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(View_makeGlass(tint: tint, interactive: interactive), in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.14), lineWidth: 0.8))
        }
        #else
        content.background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(.white.opacity(0.14), lineWidth: 0.8))
        #endif
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
private func View_makeGlass(tint: Color?, interactive: Bool) -> Glass {
    var g = Glass.regular
    if let tint { g = g.tint(tint.opacity(0.28)) }
    if interactive { g = g.interactive() }
    return g
}
#endif

/// 1.20.1：画出来的玻璃（省电档用）。不采样背后的画面，地图动的时候它不用重画
struct DrawnGlass<S: Shape>: View {
    let shape: S
    let tint: Color?
    var body: some View {
        shape.fill(Color(red: 0.06, green: 0.08, blue: 0.13).opacity(0.92))
            .overlay(shape.fill((tint ?? .white).opacity(tint == nil ? 0.06 : 0.20)))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.20), .white.opacity(0.02), .clear],
                                               startPoint: .top, endPoint: .center)))
            .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.10), (tint ?? .white).opacity(0.30)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.9))
    }
}

/// 圆形玻璃图标按钮
struct GlassIconButton: View {
    let symbol: String
    var tint: Color? = nil
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(tint ?? .white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(Circle(), tint: tint, interactive: true)
    }
}

/// 玻璃进度条：玻璃管里装着发光的液体
struct GlassMeter: View {
    let value: Double        // 0…1
    let color: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(.white.opacity(0.06))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.55), color.opacity(0.95)], startPoint: .leading, endPoint: .trailing))
                    .overlay(alignment: .top) {
                        Capsule().fill(.white.opacity(0.45)).frame(height: max(1, height * 0.28)).padding(.horizontal, height * 0.4).padding(.top, height * 0.12)
                    }
                    .frame(width: max(height, geo.size.width * min(1, max(0, value))))
                    .shadow(color: color.opacity(0.7), radius: 5)
                Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
            }
        }
        .frame(height: height)
    }
}

/// 玻璃质感的文字：通透的渐变填充、顶部高光、底部暗影，保证可读
struct GlassText: ViewModifier {
    var tint: Color = .white
    func body(content: Content) -> some View {
        content
            .foregroundStyle(LinearGradient(colors: [tint, tint.opacity(0.78)], startPoint: .top, endPoint: .bottom))
            // 1.20：原来每段字都有两层阴影，界面每刷新一次都要多画两遍；去掉顶部那层高光阴影，只留一层暗影保证可读
            .shadow(color: .black.opacity(0.5), radius: 1.2, x: 0, y: 1)
    }
}

/// 玻璃分隔线：半透明渐变加一道高光
struct GlassDivider: View {
    var vertical = false
    var body: some View {
        if vertical {
            HStack(spacing: 0) {
                Rectangle().fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .bottom)).frame(width: 0.6)
                Rectangle().fill(.black.opacity(0.25)).frame(width: 0.6)
            }
        } else {
            VStack(spacing: 0) {
                Rectangle().fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.35), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)).frame(height: 0.6)
                Rectangle().fill(.black.opacity(0.25)).frame(height: 0.6)
            }
        }
    }
}

/// 玻璃小圆点（图例、标记）
struct GlassDot: View {
    let color: Color
    var size: CGFloat = 10
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.95), color.opacity(0.55)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size))
            .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 0.6))
            .overlay(alignment: .topLeading) { Circle().fill(.white.opacity(0.7)).frame(width: size * 0.32, height: size * 0.32).offset(x: size * 0.18, y: size * 0.14) }
            .frame(width: size, height: size)
            .shadow(color: color.opacity(0.7), radius: 3)
    }
}

extension View {
    func glassText(_ tint: Color = .white) -> some View { modifier(GlassText(tint: tint)) }
}

/// 星空背景
struct StarfieldBackground: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRNG(seed: 42)
            for _ in 0..<160 {
                let x = rng.double() * size.width, y = rng.double() * size.height
                let r = 0.4 + rng.double() * 1.2
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.25 + rng.double() * 0.6)))
            }
        }
        .background(
            RadialGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.22), Color(red: 0.01, green: 0.02, blue: 0.06)],
                           center: .center, startRadius: 40, endRadius: 600)
        )
        .ignoresSafeArea()
    }
}

// MARK: - 横屏开关：只有进入游戏时允许横屏

final class OrientationLock {
    static var allowLandscape = false

    @MainActor
    static func set(_ allow: Bool) {
        allowLandscape = allow
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows { w.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
            if !allow && UIDevice.current.userInterfaceIdiom == .phone {
                ws.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        CrashGuard.shared.start()
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return OrientationLock.allowLandscape ? .allButUpsideDown : .portrait
    }
}

/// 在学堂之外切换到《暗流》标签
final class AppRouter: ObservableObject {
    @Published var tab = 0
    /// 进入对局后收起底部标签栏，让地球占满屏幕
    @Published var hideBar = false
    static let gameTab = 5
}

private struct InGameKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var inDarkCurrent: Bool {
        get { self[InGameKey.self] }
        set { self[InGameKey.self] = newValue }
    }
}

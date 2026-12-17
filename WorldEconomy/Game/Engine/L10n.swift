import Foundation

// MARK: - 多语言（1.13）
// 代码和存档里一律用中文做「钥匙」，显示的时候再翻译：
// - LS("模板 {0}", 参数…)：界面文字。模板按当前语言换掉，字符串参数也会顺手翻译（城市名、国家名、货物名…）。
// - LD(文字)：运行时来的文字（配置里的名字、城市名），能翻就翻，翻不了原样显示。
// 译文在 Resources/Game/lang_en.json、lang_ja.json、lang_es.json；城市、港口、机场的英文名在 lang_places.json。
// 城市名在英文、日文、西班牙文里都用英文。

enum GameLanguage: String, CaseIterable, Identifiable {
    case system, zh, en, ja, es
    var id: String { rawValue }

    /// 选项上显示的名字：语言名用它自己的写法
    var label: String {
        switch self {
        case .system: return LS("跟随系统")
        case .zh: return "中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .es: return "Español"
        }
    }
}

final class L10n {
    static let shared = L10n()
    static let defaultsKey = "dc.language"

    /// 现在用的语言：zh / en / ja / es
    private(set) var code = "zh"
    private var table: [String: String] = [:]
    private var fallback: [String: String] = [:]
    private var places: [String: String] = [:]

    private init() { reload() }

    /// 玩家在设置里选的（可能是「跟随系统」）
    static var choice: GameLanguage {
        get { GameLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey); shared.reload() }
    }

    /// 系统语言 → 游戏语言：中文、日文、西班牙文以外都用英文
    static func systemCode() -> String {
        for l in Locale.preferredLanguages {
            let p = l.lowercased()
            if p.hasPrefix("zh") { return "zh" }
            if p.hasPrefix("ja") { return "ja" }
            if p.hasPrefix("es") { return "es" }
            if p.hasPrefix("en") { return "en" }
        }
        return "en"
    }

    func reload() {
        var c = Self.choice == .system ? Self.systemCode() : Self.choice.rawValue
        let env = ProcessInfo.processInfo.environment
        if let forced = env["DC_LANG"] { c = forced }
        else if env["DARKCURRENT_RESOURCES"] != nil { c = "zh" }   // 平衡测试用中文
        // 截图：-shot 名字_en / _ja / _es
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-shot"), i + 1 < args.count {
            for l in ["en", "ja", "es", "zh"] where args[i + 1].hasSuffix("_" + l) { c = l }
        }
        code = c
        table = [:]; fallback = [:]; places = [:]
        guard c != "zh" else { return }
        table = Self.load("lang_\(c)")
        if c != "en" { fallback = Self.load("lang_en") }
        places = Self.load("lang_places")
    }

    private static func load(_ name: String) -> [String: String] {
        guard let url = gameResourceURL(name, "json"), let data = try? Data(contentsOf: url),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return [:] }
        return d
    }

    @inline(__always) func t(_ s: String) -> String {
        code == "zh" ? s : (table[s] ?? fallback[s] ?? s)
    }

    @inline(__always) func d(_ s: String) -> String {
        code == "zh" ? s : (table[s] ?? fallback[s] ?? places[s] ?? s)
    }

    var isChinese: Bool { code == "zh" }
}

/// 界面文字：模板里的 {0}、{1}… 换成参数
func LS(_ key: String, _ args: Any...) -> String {
    let l = L10n.shared
    var s = l.t(key)
    for (i, a) in args.enumerated() {
        let v: String
        switch a {
        case let x as String: v = l.d(x)
        case let x as Substring: v = l.d(String(x))
        default: v = String(describing: a)
        }
        s = s.replacingOccurrences(of: "{\(i)}", with: v)
    }
    return s
}

/// 运行时来的文字：能翻就翻
func LD(_ s: String) -> String { L10n.shared.d(s) }
func LD(_ s: Substring) -> String { L10n.shared.d(String(s)) }
func LD<V>(_ x: V) -> V { x }

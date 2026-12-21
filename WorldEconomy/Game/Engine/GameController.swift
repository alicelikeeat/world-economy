import Foundation
import SwiftUI
import QuartzCore
import Combine
import UIKit

// MARK: - 游戏控制器：把引擎、时间、寻路、存档和界面连起来

@MainActor
final class GameController: ObservableObject {
    private(set) var engine: GameEngine? { willSet { if publishNow { objectWillChange.send() } } }
    private var publishNow = true
    @Published var speed: Double = 1           // 0 = 暂停
    @Published var selectedCountry: String? {
        didSet {
            if selectedCountry != nil && selectedRoute != nil { selectedRoute = nil }
            if let p = selectedPlace, p.country != selectedCountry { selectedPlace = nil }
        }
    }
    /// 1.9：地图上点中的航线（弹出航线面板）
    @Published var selectedRoute: Int? {
        didSet {
            if selectedRoute != nil && selectedCountry != nil { selectedCountry = nil }
            if selectedRoute != nil && selectedPlace != nil { selectedPlace = nil }
        }
    }
    /// 1.10：下次刷新地图时把镜头拉到这里（米）
    var pendingFocus: (point: GeoPoint, distance: Double)?
    /// 1.10：地图上点中的城市、港口、机场或自己的建筑（左上角城市标签）
    @Published var selectedPlace: PlaceRef? {
        didSet { if let p = selectedPlace, selectedCountry != p.country { selectedCountry = p.country } }
    }
    @Published var modalPause = false          // 打开面板时暂停
    /// 1.17：看面板时要不要暂停时间（默认不暂停）
    static let pauseOnViewKey = "darkcurrent.pauseOnView"
    static var pauseOnView: Bool { UserDefaults.standard.bool(forKey: pauseOnViewKey) }
    /// 1.17：开着面板（地图大半被挡住），地图上的船和飞机少挪几次，省电
    @Published var viewingPanel = false
    /// 切到别的标签、或者 app 到后台时，暂停时间和地图渲染
    @Published var suspended = false { didSet { link?.isPaused = suspended } }
    @Published var toast: String?
    /// 1.6：刚解锁的勋章（顶上弹一下）
    @Published var medal: AchievementDef?
    private var medalQueue: [AchievementDef] = []
    @Published private(set) var computingRoute = false
    @Published private(set) var ended = false

    let world = WorldData.shared
    let cfg = GameConfig.shared
    let cloud: CloudService = OfflineCloud.shared
    private(set) lazy var router = SeaRouter(world: world)

    /// 地球每帧回调（更新船和飞机的位置）
    var onFrame: ((GameEngine) -> Void)?
    /// 状态有结构变化时（航线增减、渗透变化）通知地球重画
    @Published private(set) var structureVersion = 0

    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var lastPublish: CFTimeInterval = 0
    /// 1.20：AI 代管上次做决定的时间
    private var lastPilot: CFTimeInterval = 0
    static let pilotInterval: CFTimeInterval = 1.0 / 6
    /// 1.20：上次因为换了一天而让地图重画的时间（快进时一秒最多一次）
    private var lastDayBump: CFTimeInterval = 0
    private var lastStructureDay = -1
    private var lastSaveDay = 0
    private var rerouting = Set<Int>()
    /// 时间停着的时候（暂停、看面板、等决定）只用很低的频率醒来
    private var linkIdle = false
    private var energy: EnergyMode = .balanced
    private var energySub: AnyCancellable?

    init() {
        if SaveSlots.thumbnailer == nil { SaveSlots.thumbnailer = SaveThumbnail.render }
        energy = EnergyMonitor.shared.effective
        GlassBudget.update(energy)
        HeatRecorder.shared.startIfNeeded()
        energySub = EnergyMonitor.shared.objectWillChange.sink { [weak self] _ in
            // objectWillChange 在改值之前发，下一轮再读
            DispatchQueue.main.async { self?.energyChanged() }
        }
    }

    private func energyChanged() {
        let m = EnergyMonitor.shared
        let new = m.effective
        guard new != energy else { return }
        let wasForced = energy != .saver && new == .saver && m.forcedSaver
        energy = new
        GlassBudget.update(new)
        applyRate()
        objectWillChange.send()
        if wasForced && engine != nil {
            showToast(m.lowPower ? LS("低电量模式：画面已切到省电") : LS("手机有点热，画面已自动切到省电"))
        }
    }

    /// 当前用的画面档位（地图那边按它调刷新频率和标记数量）
    var energyMode: EnergyMode { energy }
    /// 1.17：AI 代管或旁观时，90 秒没碰屏幕就降低刷新频率，长时间挂着也不烫手
    private(set) var autoIdle = false
    static let autoIdleAfter: CFTimeInterval = 45
    static let handsOffAfter: CFTimeInterval = 60

    /// 时间是不是在走（船和飞机只有这时才会动）
    var advancing: Bool {
        guard let e = engine else { return false }
        return speed > 0 && !modalPause && !suspended && !e.state.blocked && !e.state.outcome.isOver
    }

    /// 1 倍速时，1 秒 = 0.3 天（普通局大约 40 分钟）
    static let daysPerSecond = 0.3
    /// 倍速档位：点一下循环
    static let speeds: [Double] = [1, 2, 4, 8]

    // 震动反馈：新分部、追捕升级、弹出需要决定的事件
    private var lastBranches = -1
    private var lastHunt = -1
    private let notify = UINotificationFeedbackGenerator()
    private let tap = UIImpactFeedbackGenerator(style: .medium)

    var isPlaying: Bool { engine != nil && !(engine?.state.outcome.isOver ?? true) }
    /// 旁观模式：自动经营替你的集团做决定
    private var pilot: AutoPilot?
    private var pilotSea = false
    var isSpectating: Bool { engine?.state.isSpectator ?? false }

    // MARK: 开局 / 读档

    func newGame(hq: String, difficultyID: String, weekly: WeeklyChallenge?, store: DataStore?, endless: Bool = false, spectator: Bool = false, startOptions: [String] = []) {
        let seed = weekly?.seed ?? UInt64.random(in: 1...UInt64.max - 1)
        var econ: [CountryEcon]? = nil
        if let store {
            econ = world.countries.map { c in
                var e = CountryEcon(population: c.population, gdpPerCapita: c.gdpPerCapita, tariff: c.tariff, tradeShare: c.tradeShare)
                // 每周挑战用固定数据，保证大家条件一样
                guard weekly == nil, Country.with(id: c.id) != nil else { return e }
                if let p = store.series(c.id, Indicator.population.id).last?.value, p > 0 { e.population = p }
                if let g = store.series(c.id, Indicator.gdpPerCapita.id).last?.value, g > 0 { e.gdpPerCapita = g }
                let ex = store.series(c.id, Indicator.exports.id).last?.value ?? 0
                let im = store.series(c.id, Indicator.imports.id).last?.value ?? 0
                if ex + im > 0 { e.tradeShare = min(200, ex + im) }
                // 股市的长期走势跟着真实的经济增速
                if let g = store.series(c.id, Indicator.gdpGrowth.id).last?.value { e.growth = max(-8, min(12, g)) }
                return e
            }
        }
        engine = GameEngine.newGame(world: world, cfg: cfg, hq: weekly?.hq ?? hq, difficultyID: weekly?.difficultyID ?? difficultyID,
                                    seed: seed, weekly: weekly?.id, econ: econ, endless: weekly == nil && endless && !spectator,
                                    spectator: weekly == nil && spectator, startOptions: weekly == nil ? startOptions : [])
        ended = false
        speed = 1
        selectedCountry = nil
        pilot = (engine!.state.isSpectator || engine!.isAutoManaged) ? AutoPilot(seed: seed ^ 0x5EED) : nil
        selectedRoute = nil
        selectedPlace = nil
        lastSaveDay = 0
        lastBranches = -1
        lastHunt = -1
        bumpStructure()
        SaveStore.startNew(engine!.state)
        start()
    }

    @discardableResult
    func continueGame() -> Bool {
        guard let loaded = SaveStore.loadActive(), !loaded.state.outcome.isOver else { return false }
        let s = loaded.state
        if loaded.usedBackup > 0 {
            showToast(LS("存档读不出来，已回到第 {0} 天的自动存档", s.dayInt))
            SaveStore.save(s)
        }
        CrashGuard.shared.willOpenSave()
        var e = GameEngine(state: s, world: world, cfg: cfg)
        e.upgradeToV4()
        e.repairLoadedState()
        engine = e
        pilot = (e.state.isSpectator || e.isAutoManaged) ? AutoPilot(seed: UInt64(e.state.dayInt + 7)) : nil
        selectedRoute = nil
        selectedPlace = nil
        ended = false
        speed = 1
        lastBranches = -1
        lastHunt = -1
        bumpStructure()
        start()
        returning()
        // 存档里还在等寻路的航线
        for r in s.routes where r.needsReroute { reroute(r.id) }
        return true
    }

    func quitToMenu() {
        if let e = engine, !e.state.outcome.isOver { SaveStore.save(e.state) }
        stop()
        engine = nil
        pilot = nil
        selectedCountry = nil
        selectedRoute = nil
        selectedPlace = nil
    }

    func save() {
        if let e = engine, !e.state.outcome.isOver { SaveStore.save(e.state) }
    }

    // MARK: 1.19 离线收益和提醒

    @Published var offlineReport: OfflineReport? = nil

    /// 到后台：AI 代管开着就记下离开的时间，排好提醒
    func leaving() {
        guard var e = engine, !e.state.outcome.isOver else { return }
        if e.canEarnOffline { e.state.leftAt = Date().timeIntervalSince1970 }
        engine = e
        LocalNotices.schedule(for: e)
    }

    /// 回到游戏（或者打开存档）：取消提醒，结算离线收益
    func returning() {
        LocalNotices.clear()
        guard var e = engine, e.state.leftAt != nil else { return }
        let r = e.settleOffline(now: Date().timeIntervalSince1970, enabled: OfflineRules.enabled)
        engine = e
        if let r {
            offlineReport = r
            SaveStore.save(e.state)
        }
    }

    /// 读一个存档位（先把正在玩的这一局存好）
    @discardableResult
    func load(slot id: String) -> Bool {
        if engine != nil { quitToMenu() }
        let before = SaveSlots.activeID
        SaveSlots.activeID = id
        if continueGame() { return true }
        SaveSlots.activeID = before
        return false
    }

    /// 把正在玩的这一局另存一份手动存档
    @discardableResult
    func saveCopy(name: String? = nil) -> SaveMeta? {
        guard let e = engine else { return nil }
        SaveStore.save(e.state)
        let m = SaveSlots.create(e.state, name: name ?? LS("{0} · 第 {1} 天", SaveSlots.defaultName(e.state), e.state.dayInt), kind: .manual)
        if m != nil { showToast(LS("已另存一份：第 {0} 天", e.state.dayInt)) }
        return m
    }

    var activeSlotID: String? { engine == nil ? nil : SaveSlots.activeID }

    // MARK: 时间

    func start() {
        stop()
        lastTime = CACurrentMediaTime()
        let l = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick(_:)))
        l.add(to: .main, forMode: .common)
        l.isPaused = suspended
        link = l
        linkIdle = false
        TouchWatcher.install()
        TouchWatcher.last = CACurrentMediaTime()
        autoIdle = false
        applyRate()
    }

    private func applyRate() {
        guard let l = link else { return }
        if linkIdle {
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 2, maximum: 4, preferred: 4)
        } else {
            let f = autoIdle ? min(15, energy.simFPS) : energy.simFPS
            l.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, f), maximum: f, preferred: f)
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    fileprivate func frame(_ t: CFTimeInterval) {
        // 1.20.1：省电档每秒只算 6 次，每次的时间差会到 0.17 秒，上限放到 0.25 秒，游戏速度不变
        let dt = min(0.25, t - lastTime)
        lastTime = t
        guard var e = engine else { return }
        PerfProbe.frame(start: t)
        if PerfProbe.recording { HeatRecorder.speed = advancing ? speed : 0 }
        defer { PerfProbe.frameEnd() }
        // 旁观模式：自动经营先做当天的决定（追击和事件也由它处理）
        // 1.20：AI 每秒想 6 次就够了；它改了引擎也不马上刷新整个界面（以前每帧都刷新一次，是 AI 代管发热的大头）
        if var p = pilot, speed > 0, !modalPause, !suspended, !e.state.outcome.isOver, t - lastPilot >= Self.pilotInterval || e.state.blocked {
            lastPilot = t
            let blockedBefore = e.state.blocked
            let req = p.act(&e)
            pilot = p
            publishNow = blockedBefore != e.state.blocked || req != nil
            engine = e
            publishNow = true
            if let req, !pilotSea { pilotOpenSea(req) }
        }
        let running = advancing
        if running == linkIdle { linkIdle = !running; applyRate() }
        // 1.20：自己玩的时候 60 秒没碰屏幕也算挂着；AI 代管或旁观时 45 秒
        let idleAfter = (e.isAutoManaged || e.state.isSpectator) ? Self.autoIdleAfter : Self.handsOffAfter
        let idleNow = t - TouchWatcher.last > idleAfter
        if idleNow != autoIdle { autoIdle = idleNow; applyRate(); objectWillChange.send() }
        if running {
            let before = e.state.routes.count
            e.advance(dt * speed * Self.daysPerSecond)
            publishNow = false
            engine = e
            publishNow = true
            if !(e.state.expansion?.fresh.isEmpty ?? true) { harvestAchievements() }
            if t - lastPublish > (autoIdle ? max(1.0, energy.publishInterval) : energy.publishInterval) { lastPublish = t; PerfProbe.count(.publish); objectWillChange.send() }
            if e.state.routes.count != before { bumpStructure() }
            else if e.state.dayInt != lastStructureDay && t - lastDayBump >= 1.0 { lastDayBump = t; bumpStructure() }
            for r in e.state.routes where r.needsReroute && !rerouting.contains(r.id) { reroute(r.id) }
            if e.state.dayInt - lastSaveDay >= 30 { lastSaveDay = e.state.dayInt; SaveStore.save(e.state) }
            if e.state.outcome.isOver && !ended { gameEnded() }
            if e.state.pending != nil && !e.autoHandles("events") { objectWillChange.send(); tap.impactOccurred() }
            if e.state.chase != nil && !e.autoHandles("chase") { objectWillChange.send(); notify.notificationOccurred(.error) }
            haptics(e)
        }
        onFrame?(e)
    }

    private func haptics(_ e: GameEngine) {
        let b = e.countriesAtTarget, h = e.state.agent.huntLevel
        if lastBranches >= 0 && b > lastBranches { notify.notificationOccurred(.success) }
        if lastHunt >= 0 && h > lastHunt { notify.notificationOccurred(.warning) }
        lastBranches = b
        lastHunt = h
    }

    private func bumpStructure() {
        lastStructureDay = engine?.state.dayInt ?? -1
        structureVersion &+= 1
    }

    private func gameEnded() {
        ended = true
        guard let e = engine else { return }
        SaveStore.finish(e.state)
        if e.state.cheated == true || e.state.isSpectator { return }
        // 1.14：建了国又赢下来，就解锁太空篇
        SpaceUnlock.record(won: e.state.outcome == .won, nation: e.myNation != nil, score: e.score)
        // 1.15：赢下太空篇，就解锁多重宇宙篇
        RiftUnlock.record(won: e.state.outcome == .won, space: e.isSpaceGame, score: e.score)
        let entry = ScoreEntry(week: e.state.weekly, player: LS("我"), score: e.score, stars: e.state.stars,
                               days: e.state.endDay ?? e.state.dayInt, won: e.state.outcome == .won, hq: e.state.hq, date: Date())
        Task { await cloud.submit(entry) }
    }

    // MARK: 玩家操作

    /// 玩家亲手做的操作。AI 旁观时不让动手（界面都能看），只提示用干预点
    func act(_ f: (inout GameEngine) -> Void) {
        if isSpectating {
            showToast(engine?.canMeddleAtAll == true ? LS("旁观模式只能看，想插手请用「干预」") : LS("旁观模式只能看，这局选的是纯旁观"))
            return
        }
        mutate(f)
    }

    /// AI 旁观时花干预点
    @discardableResult
    func meddle(_ k: MeddleKind, group: String?, country: String?) -> String? {
        guard let e = engine else { return LS("游戏还没开始") }
        if let err = e.canMeddle(k, group: group, country: country) { return err }
        mutate { $0.applyMeddle(k, group: group, country: country) }
        notify.notificationOccurred(.success)
        return nil
    }

    /// 调 AI 强度：旁观时也能随时调（不算动手）
    func tune(_ f: (inout GameEngine) -> Void) {
        mutate(f)
        notify.notificationOccurred(.success)
    }

    func mutate(_ f: (inout GameEngine) -> Void) {
        guard var e = engine else { return }
        f(&e)
        engine = e
        bumpStructure()
        if !(e.state.expansion?.fresh.isEmpty ?? true) { harvestAchievements() }
    }

    /// 把引擎里新拿到的成就记进勋章墙，逐个弹出提示
    private func harvestAchievements() {
        guard var e = engine else { return }
        let ids = e.takeFreshAchievements()
        engine = e
        // AI 代管期间达成的成就不算
        if e.isAutoManaged { return }
        let new = AchievementStore.shared.record(ids, hq: e.state.hq, day: e.state.dayInt, difficulty: e.state.difficultyID)
        let defs = new.compactMap { cfg.expansion.achievement($0) }
        guard !defs.isEmpty else { return }
        medalQueue += defs
        notify.notificationOccurred(.success)
        if medal == nil { showNextMedal() }
    }

    private func showNextMedal() {
        guard !medalQueue.isEmpty else { medal = nil; return }
        let m = medalQueue.removeFirst()
        medal = m
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if self.medal == m { self.showNextMedal() }
        }
    }

    func showToast(_ s: String) {
        toast = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self.toast == s { self.toast = nil }
        }
    }

    /// 后台计算海上航线
    func seaPath(from a: String, to b: String) async -> (path: [GeoPoint], chokepoints: Set<String>, closed: Set<String>)? {
        let closed = engine?.closedChokepoints ?? []
        let r = router
        computingRoute = true
        defer { computingRoute = false }
        return await Task.detached(priority: .userInitiated) { () -> (path: [GeoPoint], chokepoints: Set<String>, closed: Set<String>)? in
            guard let p = r.route(from: a, to: b, closed: closed) else { return nil }
            return (path: p, chokepoints: r.chokepointsOn(p), closed: closed)
        }.value
    }

    func openRoute(origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool, escort: String? = nil, byPilot: Bool = false) async -> String? {
        guard let e = engine else { return LS("游戏还没开始") }
        if e.state.isSpectator && !byPilot { return LS("旁观模式里航线由 AI 来开") }
        if let err = e.canOpen(origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling) { return err }
        var path: [GeoPoint]? = nil
        var cps = Set<String>(), closed = Set<String>()
        if mode == .sea {
            guard let res = await seaPath(from: origin, to: dest) else { return LS("这两个港口之间暂时找不到能走的航道") }
            path = res.path; cps = res.chokepoints; closed = res.closed
        }
        var err: String?
        mutate { eng in
            switch eng.openRoute(origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling,
                                 seaPath: path, closed: closed, chokepoints: cps) {
            case .failure(let f): err = f.localizedDescription
            case .success(let id): if let escort { eng.setEscort(id, escort) }
            }
        }
        return err
    }

    /// 旁观模式开海运：先在后台算航道
    private func pilotOpenSea(_ r: SeaRequest) {
        pilotSea = true
        Task {
            _ = await openRoute(origin: r.origin, dest: r.dest, mode: .sea, goodID: r.goodID, smuggling: r.smuggling, byPilot: true)
            self.pilotSea = false
        }
    }

    // MARK: 1.9 调整航线

    /// 改一条航线：起点、终点、运输方式、货物、报关方式、护航
    func editRoute(_ id: Int, origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool, escort: String?) async -> String? {
        guard let e = engine, let r = e.state.routes.first(where: { $0.id == id }) else { return LS("这条航线已经不在了") }
        if e.state.isSpectator { return LS("旁观模式里航线由 AI 来管") }
        let changed = !(r.origin == origin && r.dest == dest && r.mode == mode && r.goodID == goodID && r.smuggling == smuggling)
        if changed, let err = e.canEditRoute(id, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling) { return err }
        var path: [GeoPoint]? = nil
        var cps = Set<String>(), closed = Set<String>()
        if changed && mode == .sea && e.editNeedsReroute(r, origin: origin, dest: dest, mode: mode) {
            guard let res = await seaPath(from: origin, to: dest) else { return LS("这两个港口之间暂时找不到能走的航道") }
            path = res.path; cps = res.chokepoints; closed = res.closed
        }
        var err: String?
        mutate { eng in
            if changed {
                err = eng.editRoute(id, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling,
                                    seaPath: path, closed: closed, chokepoints: cps)
            }
            if err == nil, eng.state.routes.first(where: { $0.id == id })?.escort != escort { _ = eng.setEscort(id, escort) }
        }
        return err
    }

    /// 掉个头
    func reverseRoute(_ id: Int) async -> String? {
        guard let e = engine, let r = e.state.routes.first(where: { $0.id == id }) else { return LS("这条航线已经不在了") }
        if let err = e.canReverseRoute(id) { return err }
        return await editRoute(id, origin: r.dest, dest: r.origin, mode: r.mode, goodID: r.goodID, smuggling: r.smuggling, escort: r.escort)
    }

    // MARK: 1.9 AI 代管

    func autoHandles(_ area: String) -> Bool { engine?.autoHandles(area) ?? false }

    func setAutoManage(_ on: Bool) {
        guard let e = engine, !e.state.isSpectator else { return }
        mutate { $0.setAutoManage(on) }
        pilot = on ? (pilot ?? AutoPilot(seed: UInt64(e.state.dayInt * 31 + 11))) : nil
        notify.notificationOccurred(on ? .success : .warning)
        showToast(on ? LS("AI 接手了。随时点「接管」拿回来") : LS("你接回了集团"))
    }

    func setAutoScope(_ area: String, _ on: Bool) {
        mutate { $0.setAutoScope(area, on) }
    }

    // MARK: 街头追击

    func resolveChase(exitID: Int?, detour: Bool) {
        mutate { $0.resolveChase(exitID: exitID, detour: detour) }
        if let c = engine?.state.chase?.result { c.escaped ? notify.notificationOccurred(.success) : notify.notificationOccurred(.error) }
    }

    func endChase() {
        mutate { $0.endChase() }
        if let e = engine, e.state.outcome.isOver, !ended { gameEnded() }
    }

    private func reroute(_ id: Int) {
        guard let e = engine, let r = e.state.routes.first(where: { $0.id == id }), r.mode == .sea else { return }
        rerouting.insert(id)
        let closed = e.closedChokepoints
        let router = self.router
        let (a, b) = (r.origin, r.dest)
        Task {
            let res: ([GeoPoint]?, Set<String>) = await Task.detached(priority: .utility) { () -> ([GeoPoint]?, Set<String>) in
                let p = router.route(from: a, to: b, closed: closed)
                return (p, p.map { router.chokepointsOn($0) } ?? [])
            }.value
            self.rerouting.remove(id)
            self.mutate { $0.applyPath(id, path: res.0, closed: closed, chokepoints: res.1) }
        }
    }

    /// 赢了以后接着玩（变成无限模式）
    func continueAfterWin() {
        mutate { $0.continueAfterWin() }
        ended = false
        if let e = engine { SaveStore.save(e.state) }
        start()
    }

    func resolveEvent(_ choice: Int?) {
        mutate { $0.resolvePending(choice: choice) }
    }

    func collect(bubble id: Int) {
        if isSpectating { return }
        var reward: Int?
        mutate { reward = $0.collectBubble(id) }
        if let reward { showToast(LS("影响力 +{0}", reward)) }
    }

    // MARK: 截图用的演示局

    /// 直接生成一局进行到第 150 天左右的游戏（同步寻路，只用于截图和测试）
    /// 截图和演示用：进入游戏后自动打开的面板
    @Published var requestedSheet: GameSheet?

    func demo(days: Double = 150, sheet: GameSheet? = nil, mode: String? = nil) {
        if mode == "spectate" { demoSpectate(sheet: sheet); return }
        if let m = mode, m.hasPrefix("space") { demoSpace(mode: m, sheet: sheet); return }
        if let m = mode, m.hasPrefix("rift") { demoRift(mode: m, sheet: sheet); return }
        if mode == "load" { demoLoad(); return }
        if mode == "continue" {
            // 测试用：读手机上已有的存档（比如旧版本存的），然后高速连续跑
            let ok = continueGame()
            print("DCTEST continueGame \(ok) day \(engine?.state.dayInt ?? -1)")
            if ok { startStress() }
            return
        }
        newGame(hq: "CHN", difficultyID: "normal", weekly: nil, store: nil)
        stop()
        guard var e = engine else { return }
        e.state.cash = 80
        e.state.influence = 9
        _ = e.buy("luxury")
        let plan: [(String, TransportMode, String, Bool)] = [
            ("NLD", .sea, "electronics", false), ("USA", .sea, "electronics", false), ("BRA", .sea, "luxury", true),
            ("IND", .sea, "luxury", true), ("DEU", .air, "luxury", false), ("NGA", .sea, "electronics", true),
            ("AUS", .sea, "electronics", false), ("KAZ", .land, "electronics", false), ("VNM", .land, "luxury", true)
        ]
        for (d, m, g, s) in plan {
            var path: [GeoPoint]? = nil, cps = Set<String>()
            if m == .sea {
                path = router.route(from: "CHN", to: d, closed: [])
                if let p = path { cps = router.chokepointsOn(p) }
            }
            e.openRoute(origin: "CHN", dest: d, mode: m, goodID: g, smuggling: s, seaPath: path, closed: [], chokepoints: cps)
            e.state.cash = max(e.state.cash, 40)
        }
        var guardCount = 0
        while e.state.day < days && guardCount < 5000 {
            e.advance(0.5)
            if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 1 : nil) }
            if e.state.chase != nil {
                let c = e.safestChaseChoice()
                e.resolveChase(exitID: c.exitID, detour: c.detour)
                e.state.chase = nil
            }
            guardCount += 1
        }
        if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
        // 演示灯塔：几处安全屋、情报机构的包围圈、一点声望
        e.state.seenTutorial = true
        e.state.pending = nil
        for (i, c) in ["IND", "IND", "BRA", "NLD", "NGA"].enumerated() {
            var h = e.makeHouse(c, city: i == 1 ? e.safehouseCities(c).dropFirst().first?.name : nil)
            h.builtDay = 60 + i * 15
            h.stash = i == 0 ? 12 : 0
            e.state.safehouses.append(h)
        }
        e.state.agent.houseID = e.state.safehouses.first { $0.country == "IND" }?.id
        e.state.agent.location = "IND"
        e.state.agent.identity = "shipowner"
        e.state.agent.exposure = 46
        e.state.agent.reputation = 34
        e.state.agent.allies = ["NGA", "BRA"]
        e.state.agent.heroActs = 3
        e.state.enforcement = max(e.state.enforcement, 44)
        e.state.agent.huntLevel = 2
        e.state.agent.huntCenter = GeoPoint(lat: 24, lon: 74)
        e.state.agent.huntRadius = 2400
        // 帝国面板截图用：几个代理人、一点持仓
        let pool = e.state.recruits ?? []
        for o in pool.prefix(3) { e.state.cash = max(e.state.cash, 200); _ = e.hire(o.id) }
        // 1.6：一处战区、外星信号、几处关系网
        let d = e.state.dayInt
        e.state.ex.wars = [WarZone(id: 1, country: "SDN", title: LS("苏丹内战"), endsDay: d + 70)]
        e.state.ex.alienContact = true
        e.state.ex.alienTrades = 1
        e.state.ex.boons = e.exDef.alien.boons.prefix(1).map(\.id)
        e.state.ex.deals["BRA"] = TimedDeal(name: e.dealAgency("BRA"), endsDay: d + 120)
        e.state.ex.powers["NGA"] = TimedDeal(name: e.powerName("NGA"), endsDay: d + 60)
        e.state.ex.bribes["IND"] = d + 30
        if let i = e.state.routes.firstIndex(where: { $0.dest == "NGA" }) { e.state.routes[i].escort = e.escortOptions(.sea).first?.id }
        // 1.8：几位大人物、忠诚度的征兆、教团、升级等级、更多商品
        demoLoyalty(&e)
        if let m = mode, m.hasPrefix("nation") {
            demoNation(&e)
            // 1.18：截图直接打开国家页的某一页
            NationPane.demoTab = m == "nationbudget" ? .budget : (m == "nationdebt" ? .debt : (m == "nationindustry" ? .industry : nil))
        }
        if mode == "chase" {
            e.state.chase = nil
            e.startChase(reason: .raid)
        }
        engine = e
        selectedCountry = (sheet == nil && mode == nil) ? "IND" : nil
        if mode?.hasPrefix("nation") == true && sheet == nil { selectedCountry = nil }
        if mode == "route" || mode == "routeedit" {
            selectedCountry = nil
            selectedRoute = e.state.routes.first { $0.dest == "BRA" }?.id ?? e.state.routes.first?.id
            if mode == "routeedit", let id = selectedRoute { requestedSheet = .editRoute(id) }
        }
        if mode == "auto" || mode == "stress" {
            selectedCountry = nil
            e.state.autoManage = AutoManage(on: true, scope: AutoManage.defaultScope, days: 64, since: e.state.dayInt - 64)
            engine = e
            pilot = AutoPilot(seed: 77)
        }
        if mode != "routeedit" { requestedSheet = sheet }
        speed = 1
        if mode == "city" || mode == "citysheet" {
            demoCity(mode: mode!)
            // 截图时别让事件卡挡住城市标签
            if mode == "city" { speed = 0 }
        }
        if let m = mode, m.hasPrefix("flow") {
            demoFlow(mode: m)
            speed = 0
        }
        if let m = mode, m.hasPrefix("base") {
            demoBases(mode: m)
            speed = 0
        }
        if mode == "stress" { startStress() }
        // 1.21：新界面截图——干净的地图（没选国家）、全屏事件
        if mode == "mapclean" { selectedCountry = nil }
        if mode == "event", var e2 = engine {
            selectedCountry = nil
            e2.state.pending = PendingEvent(eventID: "demo:portmaster", title: LS("新加坡港务长想要一点「好处」"),
                text: LS("一艘运电子件的船被拦在 3 号泊位。港务长暗示，今晚之前一切都还好商量。"),
                concept: "institutions",
                choices: [ChoiceDef(label: LS("付 $4M 通融"), effects: [], hint: LS("马上放行，新加坡警觉 +2"), symbol: "banknote"),
                          ChoiceDef(label: LS("走正规手续"), effects: [], hint: LS("耽误 6 天，没有风险"), symbol: "doc.text"),
                          ChoiceDef(label: LS("换港卸货"), effects: [], hint: LS("绕到巴生港，多花 $1.2M"), symbol: "ferry")],
                country: "SGP", region: nil, cost: 4, symbol: "building.columns")
            engine = e2
        }
        bumpStructure()
        start()
    }

    /// 测试用：先离线跑一局到第 450 天（AI 代管、建基地），存档，再像玩家那样「继续这一局」读回来，然后高速连续跑
    func demoLoad() {
        demo(days: 300)
        stop()
        guard var e = engine else { return }
        var n = 0
        while e.state.day < 450 && n < 3000 {
            e.state.cash = max(e.state.cash, 400)
            if n % 2 == 0 { e.autoManageBases() }
            e.advance(1)
            if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 1 : nil) }
            if let c = e.state.chase, c.result == nil {
                let pick = e.safestChaseChoice()
                e.resolveChase(exitID: pick.exitID, detour: pick.detour)
            }
            if e.state.chase != nil { e.endChase() }
            if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
            n += 1
        }
        e.state.autoManage = AutoManage(on: true, scope: AutoManage.defaultScope, days: 0, since: e.state.dayInt)
        print("DCTEST saving day \(e.state.dayInt) bases \(e.bases.count) rivalBases \(e.rivalBases.count)")
        SaveStore.startNew(e.state)
        engine = nil
        pilot = nil
        let ok = continueGame()
        print("DCTEST continueGame \(ok)")
        startStress()
    }

    /// 测试用：AI 代管、最高速度连续跑，自动处理事件卡和追击，隔一会儿换个选中的国家和面板
    /// 测试用：进程实际占用的内存（真机按这个数杀进程）
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    func startStress() {
        speed = GameController.speeds.last ?? 8
        var tick = 0
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self, var e = self.engine else { return }
            tick += 1
            if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 1 : nil) }
            if let c = e.state.chase, c.result == nil {
                let pick = e.safestChaseChoice()
                e.resolveChase(exitID: pick.exitID, detour: pick.detour)
            }
            if e.state.chase != nil { e.endChase() }
            if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
            self.engine = e
            self.speed = GameController.speeds.last ?? 8
            if tick % 10 == 1 {
                let size = SaveSlots.pack(e.state)?.count ?? 0
                print("DCTEST mem \(Int(Self.footprintMB())) MB marks \(SatelliteMapCoordinator.markCount) save \(size / 1024) KB day \(e.state.dayInt) bases \(e.bases.count) rivalBases \(e.rivalBases.count) houses \(e.state.safehouses.count)")
            }
            if tick % 6 == 0 {
                let cs = e.bases.map(\.country) + e.state.safehouses.map(\.country)
                self.selectedCountry = cs.isEmpty ? nil : cs[tick / 6 % cs.count]
            }
        }
    }

    /// 1.10 截图用：一座城里摆满各样建筑，左上角显示城市标签
    func demoCity(mode: String) {
        guard var e = engine else { return }
        let id = "IND"
        let city = e.safehouseCities(id).first?.name ?? LS("孟买")
        e.state.cash = max(e.state.cash, 600)
        if let i = e.idx(id), e.state.countries[i].penetration < 0.6 { e.state.countries[i].penetration = 0.6 }
        for k in ["warehouse", "front", "estate", "depot"] where e.canBuildFacility(k, country: id, city: city) == nil {
            _ = e.buildFacility(k, country: id, city: city)
        }
        e.state.cash = max(e.state.cash, 180)
        e.state.pending = nil
        engine = e
        selectedRoute = nil
        selectedPlace = PlaceRef(name: city, country: id, kindName: e.city(city, in: id)?.capital == true ? LS("首都") : nil)
        if let p = e.city(city, in: id)?.point { pendingFocus = (p, 90_000) }
        if mode == "citysheet" { requestedSheet = .city(city, id) }
    }

    /// 截图用：几批货、积压的库存、饱和的市场、堵住的海关、国内分销线
    func demoFlow(mode: String) {
        demoCity(mode: "city")
        guard var e = engine else { return }
        let id = "IND"
        // 再在第二座城市开一处掩护公司，画出国内分销线
        let cities = e.safehouseCities(id).map(\.name)
        if cities.count > 1 {
            e.state.cash = max(e.state.cash, 600)
            _ = e.buildFacility("front", country: id, city: cities[1])
        }
        if cities.count > 2 { _ = e.buildFacility("warehouse", country: id, city: cities[2]) }
        // 同一个国家多送几批，市场饱和，卖不掉的进库存
        for r in e.state.routes.prefix(8) {
            let rev = e.estimate(for: r)?.revenue ?? 20
            let n = r.id % 3 == 0 ? 5 : 2
            for _ in 0..<n { e.flowArrive(r.dest); _ = e.flowDeliver(route: r, revenue: max(8, rev)) }
        }
        if let r = e.state.routes.first(where: { $0.smuggling }) ?? e.state.routes.first {
            e.flowLost(route: r, value: 26, status: "seized", note: LS("{0}从{1}出发，被{2}海关查扣", r.mode.name, e.name(r.origin), e.name(r.dest)))
        }
        // 几批有代表性的库存：快过期的、能拆解的、走私的
        let d = e.state.dayInt
        var f = e.state.flow ?? FlowState()
        let city = cities.first
        f.stock.append(StockLot(id: 9001, batch: 0, good: "electronics", country: id, city: city, value: 18.4, arrivedDay: d - 40, expiresDay: d + 6, smuggling: false))
        f.stock.append(StockLot(id: 9002, batch: 0, good: "wine", country: "NGA", city: LS("拉各斯"), value: 9.6, arrivedDay: d - 12, expiresDay: nil, smuggling: true))
        f.stock.append(StockLot(id: 9003, batch: 0, good: "coffee", country: "BRA", city: nil, value: 6.2, arrivedDay: d - 3, expiresDay: d + 38, smuggling: false, transitUntil: d + 4))
        f.queue[id] = 5.6
        f.queue["NLD"] = 1.8
        for r in e.state.routes { f.volume[r.id] = Double(r.id % 4) * 2.2 }
        e.state.flow = f
        e.state.pending = nil
        engine = e
        selectedPlace = nil
        if mode == "flowmap" {
            selectedCountry = nil
            if let p = e.def(id)?.labelPoint { pendingFocus = (p, 6_500_000) }
        } else {
            pendingFocus = nil
            requestedSheet = .flow(mode == "flowbatch" ? .batches : mode == "flowmarket" ? .markets : .stock)
        }
    }
}

extension GameController {
    /// 1.12 截图用：三个基地（一个扩张中、一个忠诚低热度高、一个还没头目），对手的基地
    func demoBases(mode: String) {
        demoCity(mode: "city")
        guard var e = engine else { return }
        e.state.cash = max(e.state.cash, 900)
        let d = e.state.dayInt
        let hs = e.state.safehouses
        guard let h1 = hs.first(where: { $0.country == "IND" }) else { return }
        let h2 = hs.first { $0.country == "BRA" }
        let h3 = hs.first { $0.country == "NGA" }
        for h in [h1, h2, h3].compactMap({ $0 }) { _ = e.makeBase(house: h.id) }
        let kinds = ["official", "customs", "banker", "fixer", "police", "trader"]
        if let b = e.base(house: h1.id) {
            let nb = e.def("IND")?.neighbors ?? []
            let f0 = e.faiths.first?.id
            let cnames = kinds.map { e.basesDef?.contact($0)?.name ?? $0 }
            let nbName = nb.first.map { e.name($0) } ?? LS("邻国")
            e.withBase(b.id) {
                $0.level = 3
                $0.boss = BaseBoss(name: LS("老秤"), origin: "promoted", business: 0.78, stealth: 0.52, network: 0.66, ambition: 0.42, loyalty: 72, faith: f0, since: d - 70)
                $0.stance = "expand"
                $0.treasury = 118
                $0.heat = 41
                $0.earned = 312; $0.paid = 109
                $0.founded = d - 90
                $0.expanded = ["IND": 0.14]
                for (i, c) in nb.prefix(2).enumerated() { $0.expanded[c] = 0.05 + 0.03 * Double(i) }
                $0.contacts = kinds.prefix(4).enumerated().map { i, k in
                    BaseContact(id: 9100 + i, kind: k, name: cnames[i], country: i == 3 && !nb.isEmpty ? nb[0] : "IND", strength: 0.55 + 0.1 * Double(i), since: d - 60 + i * 9)
                }
                $0.log = [LS("第 {0} 天：安全屋改建成基地", d - 90), LS("第 {0} 天：代理人「老秤」升为头目", d - 70), LS("第 {0} 天：在印度结交了一位地方官员", d - 61),
                          LS("第 {0} 天：升到 3 级", d - 40), LS("第 {0} 天：「老秤」在印度铺开了生意", d - 22), LS("第 {0} 天：在{1}和对手抢地盘，赢了", d - 9, nbName),
                          LS("第 {0} 天：「老秤」在印度铺开了生意", d - 3)]
                $0.candidates = nil
            }
        }
        if let h = h2, let b = e.base(house: h.id) {
            e.withBase(b.id) {
                $0.level = 2
                $0.boss = BaseBoss(name: LS("白鹭"), origin: "local", business: 0.61, stealth: 0.3, network: 0.48, ambition: 0.81, loyalty: 31, since: d - 40, warned: true)
                $0.stance = "steady"; $0.cut = "high"
                $0.treasury = 64; $0.heat = 66; $0.earned = 140; $0.paid = 70
                $0.founded = d - 50
                $0.contacts = [BaseContact(id: 9201, kind: "trader", name: LS("批发商"), country: "BRA", strength: 0.5, since: d - 30)]
                $0.log = [LS("第 {0} 天：安全屋改建成基地", d - 50), LS("第 {0} 天：请来当地的「白鹭」当头目", d - 40), LS("第 {0} 天：分成改成「多拿」", d - 20)]
                $0.candidates = nil
            }
        }
        // 对手的基地
        var w = e.baseWorld
        w.turfWon = 3; w.turfLost = 1; w.arrested = 1
        let rs = e.rivalsAlive
        for (i, r) in rs.prefix(3).enumerated() {
            let top = r.presence.sorted { $0.value > $1.value }.prefix(2).map(\.key)
            for (j, c) in top.enumerated() {
                guard let dc = e.def(c) else { continue }
                let pl = e.landingCities(c).first
                w.rivalBases.append(RivalBase(id: 9300 + i * 10 + j, rival: r.id, country: c, city: pl?.name ?? dc.name, point: pl?.point ?? dc.labelPoint,
                                              level: 1 + (i + j) % 3, boss: e.basesDef?.bossNames[(i * 3 + j) % 20] ?? LS("对手"), stance: "steady", founded: d - 30))
            }
        }
        if let r = rs.first, let pl = e.landingCities("PAK").first {
            w.rivalBases.append(RivalBase(id: 9399, rival: r.id, country: "PAK", city: pl.name, point: pl.point, level: 2, boss: LS("铁扇"), stance: "expand", founded: d - 20))
            if var all = e.state.rivals, let k = all.firstIndex(where: { $0.id == r.id }) { all[k].presence["PAK"] = max(all[k].presence["PAK"] ?? 0, 0.22); e.state.rivals = all }
        }
        w.bases = e.baseWorld.bases
        e.state.baseWorld = w
        e.state.pending = nil
        engine = e
        selectedPlace = nil
        let b1 = e.base(house: h1.id)?.id ?? 0
        switch mode {
        case "basemap":
            selectedCountry = nil
            if let p = e.def("IND")?.labelPoint { pendingFocus = (p, 6_500_000) }
        case "basesheet": pendingFocus = nil; requestedSheet = .base(b1)
        case "basehire": pendingFocus = nil; requestedSheet = .base(h3.flatMap { e.base(house: $0.id)?.id } ?? b1)
        default: pendingFocus = nil; requestedSheet = .empire(.bases)
        }
    }

    /// 截图用：代理人分层、忠诚度征兆、教团和升级等级
    func demoLoyalty(_ e: inout GameEngine) {
        let d = e.state.dayInt
        let rivalID = e.rivals.first { $0.relation == .rival }?.id
        let people: [(String, String, String, Double, String?, Double)] = [
            (LS("金雕"), "president", "NGA", 66, "orbit", 0.8),
            (LS("鲸鲨"), "minister", "IND", 74, "ledger", 0.55),
            (LS("苍鹭"), "ceo", "BRA", 41, "tide", 0.7),
            (LS("雨燕"), "techMogul", "NLD", 58, nil, 0.5),
            (LS("赤狐"), "cityOfficial", "IND", 33, "hush", 0.3),
        ]
        var ops = e.state.operatives ?? []
        for (n, sp, c, loy, f, amb) in people {
            let sd = e.opDef.specialty(sp)
            var o = Operative(id: e.state.nextID, codename: n, specialty: sp, country: c, skill: 0.62, loyalty: loy,
                              salary: (e.opDef.salaryBase + e.opDef.salarySkill * 0.62) * (sd.salaryMult ?? 1), hiredDay: max(0, d - 80))
            e.state.nextID += 1
            o.faith = f
            o.ambition = amb
            o.secrets = n == "鲸鲨" ? 3 : n == "金雕" ? 2 : 0
            if n == "苍鹭" { o.courtedBy = rivalID; o.courtedDay = d - 6; o.watchedUntil = d + 30 }
            if n == "赤狐" { o.status = .arrested; o.releaseDay = d + 24 }
            ops.append(o)
        }
        if let i = ops.indices.first, ops.count > 6 {
            ops[i].status = .defected
            ops[i].defectedTo = rivalID
            ops[i].defectedDay = d - 10
        }
        for i in ops.indices where ops[i].faith == nil && ops[i].ambition == nil {
            ops[i].ambition = 0.3
            ops[i].faith = ["tide", "ledger", nil][i % 3]
        }
        e.state.operatives = ops
        var w = FaithWorld()
        w.favor = ["tide": 68, "ledger": 55, "hush": 31, "orbit": 74]
        w.shrines = ["tide": ["BRA"], "orbit": ["NGA", "IND"]]
        w.demand = FaithDemand(faith: "tide", kind: "route", country: "PER", startDay: d - 5, endsDay: d + 25)
        w.lastDonation = ["orbit": d - 3]
        e.state.faith = w
        for u in ["bigShips", "portHub", "falseManifest", "shellCo", "localAgents", "wineCellar", "headhunters"] { e.state.upgrades.insert(u) }
        e.state.unlockedGoods.insert("wine")
        e.state.unlockedGoods.insert("coffee")
        e.state.unlockedGoods.insert("fashion")
        e.state.upgradeLevels = ["bigShips": 3, "portHub": 2, "falseManifest": 5, "localAgents": 2, "headhunters": 1]
        e.state.mastery = ["logistics": 2, "stealth": 1]
        e.state.influence = max(e.state.influence, 14)
    }

    /// 截图用：已经建国的一局，带军队、法律、对手国家和一份建国密谋
    func demoNation(_ e: inout GameEngine) {
        let d = e.state.dayInt
        let host = "IND"
        if let i = e.idx(host) { e.state.countries[i].penetration = max(e.state.countries[i].penetration, 0.86) }
        let h = e.houses(in: host).first
        let cap = h?.point ?? e.world.country(host).map { GeoPoint(lat: $0.label[0], lon: $0.label[1]) } ?? GeoPoint(lat: 19, lon: 73)
        var n = Nation(name: LS("潮汐联邦"), method: "zone", host: host, capital: cap, capitalName: LS("{0}特区", h?.city ?? LS("孟买")),
                       foundedDay: max(0, d - 70), radiusKm: e.nationDef?.method("zone").radiusKm ?? 260,
                       support: 68, legitimacy: 52, leverage: 41, nextConflictDay: d + 30)
        n.treasury = 186
        n.tariff = 0.08
        n.laws = ["freePort", "secrecy"]
        n.passports = 3
        n.recognized = ["NGA", "BRA", "SGP", "ARE", "PER"]
        n.sanctions = ["USA"]
        n.stateFaith = "orbit"
        n.units = ["coastGuard": 2, "navy": 1, "intel": 1]
        n.mercs = ["special": 1]
        n.minister = e.state.operatives?.first { $0.codename == "鲸鲨" }?.id
        n.conflicts = 3
        n.conflictsWon = 2
        // 1.18：截图里的国家经营：两块产业园、一笔国债、几个月的账
        var ec = e.freshEcon(method: "zone")
        ec.parks = [NationPark(id: 1, kind: "port", level: 2, built: d - 60, invested: 210), NationPark(id: 2, kind: "logistics", level: 1, built: d - 30, invested: 50)]
        ec.bonds = [NationBond(id: 3, amount: 100, rate: 0.055, issued: d - 50, due: d + 310)]
        ec.nextID = 4
        ec.rating = 6
        ec.population = 168
        ec.research = 24
        ec.currency = "peg"
        ec.reserves = 46
        ec.inflation = 1.2
        ec.shares = ["port": 0.24, "customs": 0.16, "services": 0.2, "security": 0.14, "lobby": 0.14, "research": 0.12]
        ec.history = [NationMonth(day: d - 60, income: 48, spend: 31, interest: 0.5), NationMonth(day: d - 30, income: 56, spend: 34, interest: 0.9),
                      NationMonth(day: d, income: 61, spend: 36, interest: 0.9)]
        ec.lastMonthDay = d
        ec.lastQuarterDay = d - 20
        ec.today = ["tariff": 1.32, "residents": 0.04, "firms": 0, "parks": 0.89, "seign": 0.01, "budget": 0.37, "parks_up": 0.14, "security": 3.2, "interest": 0.02]
        n.econ = ec
        var w = e.state.nations ?? NationWorld()
        w.mine = n
        w.lastDiplomacyDay = d - 4
        let groups = e.rivals.filter { $0.relation == .rival }
        if let r = groups.first {
            let rh = r.presence.filter { $0.key != host }.max { $0.value < $1.value }?.key ?? r.hq
            let c = e.world.country(rh)
            w.rivals.append(RivalNation(id: r.id, name: LS("{0}·北辰共和国", r.short), group: r.name, method: "proxy", host: rh,
                                        capital: c.map { GeoPoint(lat: $0.label[0], lon: $0.label[1]) } ?? GeoPoint(lat: 50, lon: 10),
                                        capitalName: LS("{0}首都", e.name(rh)), foundedDay: d - 40, radiusKm: 420, power: 4, color: r.color,
                                        econ: RivalEcon(style: "expand", treasury: 22, debt: 150, rating: 4, tariff: 0.04)))
        }
        if groups.count > 1 {
            let r = groups[1]
            let rh = r.presence.max { $0.value < $1.value }?.key ?? r.hq
            w.plots.append(NationPlot(rival: r.id, host: rh, day: d + 18, spotted: true))
        }
        e.state.nations = w
        e.state.agent.huntLevel = 1
        // 几个国家能看出强弱的 AI 强度
        if var rs = e.state.rivals {
            for i in rs.indices { rs[i].level = [3, 4, 2, 5, 1][i % 5]; rs[i].trend = [0.12, 0.31, -0.05, 0.22, -0.14][i % 5] }
            e.state.rivals = rs
        }
    }

    /// 截图用：AI 旁观模式跑到中盘
    func demoSpectate(sheet: GameSheet? = nil) {
        newGame(hq: "DEU", difficultyID: "normal", weekly: nil, store: nil, spectator: true)
        stop()
        guard var e = engine, var p = pilot else { return }
        var n = 0
        while e.state.day < 200 && n < 4000 && !e.state.outcome.isOver {
            if let c = e.state.chase, c.result == nil {
                let pick = e.safestChaseChoice()
                e.resolveChase(exitID: pick.exitID, detour: pick.detour)
            }
            if e.state.chase != nil { e.endChase() }
            if let r = p.act(&e), let path = router.route(from: r.origin, to: r.dest, closed: []) {
                _ = e.openRoute(origin: r.origin, dest: r.dest, mode: .sea, goodID: r.goodID, smuggling: r.smuggling,
                                seaPath: path, closed: [], chokepoints: router.chokepointsOn(path))
            }
            e.advance(1)
            n += 1
        }
        if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
        e.state.pending = nil
        e.state.chase = nil
        e.state.seenTutorial = true
        // 截图用：先替玩家做两次干预，干预面板里有记录可看
        if e.canMeddleAtAll, let top = e.rivalsAlive.max(by: { e.rivalValuation($0) < e.rivalValuation($1) }),
           let c = top.presence.max(by: { $0.value < $1.value })?.key {
            e.applyMeddle(.report, group: top.id, country: c)
            e.applyMeddle(.taxDown, group: nil, country: e.state.hq)
            if var m = e.state.meddle { m.points = 2; e.state.meddle = m }
        }
        if var rs = e.state.rivals {
            for i in rs.indices { rs[i].level = [5, 3, 4, 2, 1][i % 5]; rs[i].trend = [0.28, 0.09, 0.17, -0.06, -0.2][i % 5] }
            e.state.rivals = rs
        }
        e.state.pilotLevel = 3
        e.state.rubberBand = true
        engine = e
        pilot = p
        requestedSheet = sheet
        speed = 2
        bumpStructure()
        start()
    }
}

/// CADisplayLink 会强引用 target，用一个代理避免循环引用
private final class DisplayLinkProxy: NSObject {
    weak var owner: GameController?
    init(_ o: GameController) { owner = o }
    @objc func tick(_ l: CADisplayLink) {
        MainActor.assumeIsolated { owner?.frame(l.targetTimestamp) }
    }
}

// MARK: - 1.14 太空篇：截图演示和胜率模拟

extension GameController {
    /// 截图用：一局进行到中段的太空篇
    func demoSpace(mode: String, sheet: GameSheet?) {
        if mode == "spacesim" { Self.runSpaceSim() }
        newGame(hq: "USA", difficultyID: "normal", weekly: nil, store: nil, startOptions: ["space", "prestige60"])
        stop()
        guard var e = engine else { return }
        var n = 0
        let target = mode == "spaceearly" ? 20.0 : 170.0
        while e.state.day < target && n < 4000 {
            e.spaceAutoStep()
            e.advance(0.5)
            if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 1 : nil) }
            if e.state.chase != nil {
                let c = e.safestChaseChoice()
                e.resolveChase(exitID: c.exitID, detour: c.detour)
                e.endChase()
            }
            n += 1
        }
        if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
        e.state.seenTutorial = true
        e.state.pending = nil
        e.state.cash = max(e.state.cash, 260)
        // 让截图里有几班在天上、一艘外星商船
        e.spaceAutoStep(smuggleEvery: 2)
        if e.space?.alien == nil, let d = e.spaceDef {
            let col = e.space?.outposts.first?.colony ?? d.colonies[0].id
            let boon = d.boons.first { !(e.space?.boons.contains($0.id) ?? false) }?.id
            let until = e.state.dayInt + 15
            e.withSpace { $0.alien = AlienVisit(colony: col, until: until, boon: boon) }
        }
        // 1.16：截图里要有你的国家和一个 AI 商会的国家，还有一班星城之间直达的货船
        if mode.hasPrefix("spacestates") || mode == "space", let d = e.spaceDef, let sd = d.states {
            if e.myPlanetStates.isEmpty, let o = e.space?.outposts.max(by: { $0.level < $1.level }), let body = d.colony(o.colony)?.body {
                e.withSpace { s in
                    if let i = s.outposts.firstIndex(where: { $0.colony == o.colony }) { s.outposts[i].level = max(s.outposts[i].level, sd.foundLevel) }
                }
                e.state.cash += e.foundCost(body)
                e.state.influence += sd.foundInfluence
                _ = e.foundState(body)
            }
            if !e.spaceNations.contains(where: { !$0.mine }), let r = e.rivalsAlive.first,
               let b = d.bodies.first(where: { e.spaceNation(on: $0.id) == nil }) {
                let n = SpaceNation(body: b.id, name: e.stateName(b.id, ai: true), owner: r.id, ownerName: LD(r.name), founded: e.state.dayInt - 12)
                e.withSpace { s in s.nations = (s.nations ?? []) + [n] }
            }
            if let o = e.space?.outposts.first(where: { !e.interDestinations(from: $0.colony).isEmpty }), let to = e.interDestinations(from: o.colony).first {
                e.withSpace { s in
                    if let i = s.outposts.firstIndex(where: { $0.colony == o.colony }) { s.outposts[i].stock = max(s.outposts[i].stock, 4) }
                }
                let saved = e.space?.flights
                if e.flightsInAir >= e.flightSlots { e.withSpace { $0.flights.removeLast() } }
                if !e.shipInter(from: o.colony, to: to.id), let saved { e.withSpace { $0.flights = saved } }
            }
        }
        // 1.17：日冕族截图——水星前哨满级、近日轨道站建好、交换过几次、刮过两场风暴
        if mode.hasPrefix("spacecorona"), let d = e.spaceDef, let cd = d.corona {
            let day0 = e.state.dayInt
            e.withSpace { s in
                if let i = s.outposts.firstIndex(where: { $0.colony == cd.stationColony }) {
                    s.outposts[i].level = max(s.outposts[i].level, cd.stationLevel)
                } else {
                    s.outposts.append(Outpost(colony: cd.stationColony, level: cd.stationLevel, stock: 3, built: day0 - 40))
                }
            }
            e.state.cash += cd.stationCost
            if !e.hasStation { _ = e.buildStation() }
            e.state.pending = nil
            let day = e.state.dayInt
            e.withCorona { c in
                c.resonance = 64; c.crystals = 14; c.exchanges = 7; c.storms = 2
                c.lastRoutes = 0; c.lastLayout = 0; c.lastMarketDay = day - 90
                c.nextStorm = day + 9
                // 截图里先看近日轨道站页面，科研机构的事件留到真正玩的时候
                c.research = "ignored"
            }
        }
        if mode == "spaceincident", let d = e.spaceDef, let c = d.colony("marsValley") {
            let f = SpaceFlight(id: e.state.nextID, colony: c.id, outbound: true, good: "electronics", pods: 6, value: e.podValue("electronics") * 6,
                                departDay: e.state.day - 30, arriveDay: e.state.day, smuggle: true, escort: false, slingshot: false)
            e.state.nextID += 1
            e.holdFlight(f, c)
        }
        // 1.19：星球国家经营页的截图
        PlanetPane.demoBody = nil
        if mode.hasPrefix("spacestatesecon"), let n = e.myPlanetStates.first {
            let day = e.state.dayInt
            e.withSpaceNation(n.body) { n in
                var ec = n.econ ?? PlanetEcon(lastMonthDay: day)
                ec.treasury = max(ec.treasury, 64)
                if ec.port == 0 { ec.port = 1; ec.portInvested = 70 }
                if ec.bonds.isEmpty { ec.bonds = [NationBond(id: 1, amount: 50, rate: 0.055, issued: day - 40, due: day + 320)]; ec.nextID = 2 }
                if ec.history.count < 4 {
                    ec.history = (0..<6).map { i in NationMonth(day: day - 180 + i * 30, income: 28 + Double(i) * 3, spend: 14 + Double(i % 3) * 2, interest: 0.2) }
                }
                ec.paidOut = max(ec.paidOut, 86)
                n.econ = ec
            }
            let hname = LS("{0}太空港的股份", LD(d0Name(e, "venus")))
            e.withSpace { s in s.holdings = [NationHolding(id: 1, name: hname, income: 0.36, day: day - 20)] }
            e.advance(1)
            e.state.pending = nil
            PlanetPane.demoBody = n.body
            PlanetPane.demoTab = mode.hasSuffix("budget") ? .budget : (mode.hasSuffix("debt") ? .debt : (mode.hasSuffix("port") ? .port : .overview))
        }
        if mode == "spaceoffline" { offlineReport = OfflineReport(minutes: 185, days: 6.2, amount: 148) }
        engine = e
        SpaceSheet.demoPlanet = mode == "spaceplanet" ? "mars" : (mode == "spacemoon" ? "moon" : (mode == "spacecorona" ? "corona" : nil))
        SpaceSheet.demoLaunch = mode == "spacelaunch" ? "marsValley" : nil
        requestedSheet = sheet
        speed = (mode == "spaceincident" || mode == "spacehud" || mode.hasPrefix("spacestatesecon")) ? 0 : 1
        bumpStructure()
        start()
    }

    /// 胜率模拟：每个难度跑几局，打印结果（在截图流程的日志里看）
    static func runSpaceSim() {
        let world = WorldData.shared, cfg = GameConfig.shared
        for diff in ["easy", "normal", "hard", "nightmare"] {
            var wins = 0, days: [Int] = []
            for seed in 1...6 {
                var e = GameEngine.newGame(world: world, cfg: cfg, hq: ["USA", "CHN", "FRA", "IND", "JPN", "BRA"][seed - 1], difficultyID: diff,
                                           seed: UInt64(seed * 7919), weekly: nil, startOptions: ["space", "prestige40"])
                var n = 0
                while !e.state.outcome.isOver && e.state.day < 1500 && n < 7000 {
                    e.spaceAutoStep()
                    e.advance(0.5)
                    if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 2 : nil) }
                    if e.state.chase != nil {
                        let c = e.safestChaseChoice()
                        e.resolveChase(exitID: c.exitID, detour: c.detour)
                        e.endChase()
                    }
                    n += 1
                }
                let s = e.space
                if e.state.outcome == .won { wins += 1; days.append(e.state.dayInt) }
                print("DCSPACE \(diff) seed \(seed) outcome \(e.state.outcome) day \(e.state.dayInt) outposts \(s?.outposts.count ?? 0)/\(e.spaceWinColonies) revenue \(Int(s?.revenue ?? 0))/\(Int(e.spaceRevenueTarget)) cash \(Int(e.state.cash)) landed \(s?.landed ?? 0) seized \(s?.seized ?? 0) pad \(s?.padLevel ?? 0) enforcement \(Int(e.state.enforcement))")
            }
            print("DCSPACE SUMMARY \(diff) wins \(wins)/6 days \(days)")
        }
    }
}

// MARK: - 1.15 多重宇宙篇：截图演示

extension GameController {
    /// 截图用：一局进行到中段的多重宇宙篇
    func demoRift(mode: String, sheet: GameSheet?) {
        newGame(hq: "USA", difficultyID: "normal", weekly: nil, store: nil, startOptions: ["rift", "prestige60"])
        stop()
        guard var e = engine else { return }
        var n = 0
        while e.state.day < 190 && n < 5000 {
            e.riftAutoStep()
            e.advance(0.5)
            if e.state.pending != nil { e.resolvePending(choice: e.state.pending?.choices.isEmpty == false ? 0 : nil) }
            if e.state.chase != nil {
                let c = e.safestChaseChoice()
                e.resolveChase(exitID: c.exitID, detour: c.detour)
                e.endChase()
            }
            n += 1
        }
        if e.state.outcome.isOver { e.state.outcome = .playing; e.state.endDay = nil }
        e.state.seenTutorial = true
        e.state.pending = nil
        e.state.cash = max(e.state.cash, 300)
        // 截图里要有锚点、在路上的货、一处回响
        if let d = e.riftDef {
            for w in d.worlds where e.anchors(in: w.id).isEmpty {
                if let p = w.goods.first?.from.first { e.state.cash += e.anchorBuildCost(w.id); _ = e.buildAnchor(w.id, p) }
            }
            if e.rift?.echoes.isEmpty ?? true, let a = e.anchors(in: "prohibition").first {
                if a.level < d.echoLevel { e.state.cash += e.anchorUpgradeCost(a); _ = e.upgradeAnchor(a.world, a.port) }
                e.state.cash += 60
                _ = e.placeEcho("prohibition", "jazzTrust")
            }
        }
        e.riftAutoStep()
        if mode == "riftincident", let d = e.riftDef, let w = d.world("prohibition") {
            let a = e.anchors(in: w.id).first
            let r = RiftRun(id: e.state.nextID, world: w.id, from: a?.port ?? "havana", toWorld: w.id, to: "chicago", good: "rum", crates: 7,
                            cost: 21, departDay: e.state.day - 6, arriveDay: e.state.day, smuggle: true, future: false)
            e.state.nextID += 1
            e.holdRun(r)
        }
        engine = e
        RiftSheet.demoWorld = mode == "riftworld" ? "prohibition" : (mode == "riftfuture" ? "drowned2080" : (mode == "riftcold" ? "coldwar" : nil))
        RiftSheet.demoSend = mode == "riftsend" ? (e.anchors(in: "drowned2080").first.map { "drowned2080.\($0.port)" } ?? "") : nil
        requestedSheet = sheet
        speed = (mode == "riftincident" || mode == "rifthud") ? 0 : 1
        bumpStructure()
        start()
    }
}

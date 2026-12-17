import Foundation

// MARK: - 街头追击
// 包围圈收拢、或者灯塔所在的安全屋被突袭时，镜头拉到城市街道上。
// 玩家在倒计时里挑一个出口（地铁、港口、机场、另一间安全屋、高速）和一条路线（主路或小路），
// 主路可能被设了路障。灯塔不战斗，只能躲和跑。

enum ChaseReason: String, Codable { case ring, raid }

struct ChaseRoute: Codable, Hashable {
    var detour: Bool          // false = 主路，true = 绕小路
    var blocked: Bool         // 有没有路障
    var risk: Double          // 被抓的概率
}

struct ChaseExit: Codable, Hashable, Identifiable {
    var id: Int
    var kind: String          // metro / port / airport / safehouse / highway
    var name: String
    var point: GeoPoint
    var houseID: Int? = nil   // 逃去的安全屋
    var dest: String? = nil   // 逃去的国家（港口、机场、高速）
    var routes: [ChaseRoute]
}

struct ChaseResult: Codable, Hashable {
    var escaped: Bool
    var title: String
    var text: String
    var exitID: Int?
    var detour: Bool
}

struct ChaseState: Codable, Hashable {
    var reason: ChaseReason
    var country: String
    var city: String
    var center: GeoPoint
    var exits: [ChaseExit]
    var startedDay: Int
    var result: ChaseResult? = nil
    /// 被抓到但会结束这局（追击画面播完再结算）
    var captured = false
}

extension GameEngine {

    var chaseDef: ChaseDef { cfg.business.chase }

    /// 这次追击的基础风险（不算出口和路线）
    private func chaseBaseRisk(_ country: String) -> Double {
        let d = chaseDef
        var r = 0.0
        r += d.perPolice * Double(oversightLevel(country, .police))
        r += d.perHunt * Double(state.agent.huntLevel)
        r += d.exposureMax * (state.agent.identity == nil ? 1 : state.agent.exposure / 100)
        r -= d.allyCut * Double(state.agent.allies.count)
        r -= d.reputationCutAt100 * state.agent.reputation / 100
        r += min(d.repeatPenaltyMax, d.repeatPenalty * Double(state.agent.chases ?? 0))
        r -= operativeChaseCut(country)
        if hasPower(country) { r -= exDef.localPower.chaseCut }
        return r
    }

    private func clampRisk(_ r: Double) -> Double { min(0.95, max(0.05, r)) }

    /// 开始一场街头追击，时间停住，等玩家选路线
    mutating func startChase(reason: ChaseReason, from: GeoPoint? = nil) {
        guard state.chase == nil, !state.outcome.isOver else { return }
        let country = state.agent.location
        let center = from ?? agentPoint
        let city = currentHouse?.city ?? PlacesData.shared.topCities(country, limit: 1).first?.name ?? name(country)
        let d = chaseDef
        let base = chaseBaseRisk(country)
        let police = Double(oversightLevel(country, .police))
        var exits: [ChaseExit] = []
        var nextID = 1

        func routes(_ kind: String) -> [ChaseRoute] {
            let r0 = cfg.business.exit(kind).risk + base
            let fastBlocked = state.rng.chance(min(d.blockMax, d.blockBase + d.blockPerPolice * police))
            let slowBlocked = state.rng.chance(d.detourBlock)
            return [
                ChaseRoute(detour: false, blocked: fastBlocked, risk: clampRisk(r0 + (fastBlocked ? d.blockedRisk : 0))),
                ChaseRoute(detour: true, blocked: slowBlocked, risk: clampRisk(r0 + d.detourRisk + (slowBlocked ? d.blockedRisk : 0)))
            ]
        }
        func offset(_ p: GeoPoint, km: Double, ang: Double) -> GeoPoint {
            GeoPoint(lat: p.lat + km / 111 * sin(ang), lon: p.lon + km / (111 * max(0.2, cos(p.lat * .pi / 180))) * cos(ang))
        }
        let places = PlacesData.shared.byCountry[country] ?? []

        // 地铁：大城市才有
        let pop = PlacesData.shared.topCities(country, limit: 6).first { $0.name == city }?.populationK ?? 0
        if pop >= 800 || places.isEmpty {
            exits.append(ChaseExit(id: nextID, kind: "metro", name: LS("{0}地铁站", city), point: offset(center, km: 1.2, ang: state.rng.double() * 6.28),
                                   routes: routes("metro")))
            nextID += 1
        }
        // 另一间安全屋：同城优先，其次同国
        let others = state.safehouses.filter { $0.country == country && $0.id != currentHouse?.id }
            .sorted { Geo.distanceKm(housePoint($0), center) < Geo.distanceKm(housePoint($1), center) }
        if let h = others.first {
            exits.append(ChaseExit(id: nextID, kind: "safehouse", name: houseName(h), point: housePoint(h), houseID: h.id, routes: routes("safehouse")))
            nextID += 1
        }
        // 港口、机场：离得最近的那个，目的地是别国的安全屋（没有就挑一个邻近国家）
        let abroad = state.safehouses.filter { $0.country != country }
        func farDest() -> String? {
            if let h = abroad.min(by: { (cstate($0.country)?.alert ?? 0) < (cstate($1.country)?.alert ?? 0) }) { return h.country }
            return def(country)?.neighbors.first
        }
        for kind in [PlaceDef.Kind.port, .airport] {
            let cand = places.filter { $0.kind == kind }.min { Geo.distanceKm($0.point, center) < Geo.distanceKm($1.point, center) }
            guard let p = cand, Geo.distanceKm(p.point, center) < 400, let dest = farDest() else { continue }
            let k = kind == .port ? "port" : "airport"
            exits.append(ChaseExit(id: nextID, kind: k, name: p.name, point: p.point, dest: dest, routes: routes(k)))
            nextID += 1
        }
        // 高速：开往一个邻国
        if let nb = def(country)?.neighbors.min(by: { (cstate($0)?.alert ?? 0) < (cstate($1)?.alert ?? 0) }) {
            exits.append(ChaseExit(id: nextID, kind: "highway", name: LS("往{0}的高速", name(nb)), point: offset(center, km: 9, ang: state.rng.double() * 6.28),
                                   dest: nb, routes: routes("highway")))
            nextID += 1
        }
        if exits.isEmpty {
            exits.append(ChaseExit(id: nextID, kind: "metro", name: LS("{0}老城区", city), point: offset(center, km: 1.5, ang: 1),
                                   routes: routes("metro")))
        }
        state.chase = ChaseState(reason: reason, country: country, city: city, center: center, exits: exits, startedDay: state.dayInt)
        state.agent.chases = (state.agent.chases ?? 0) + 1
        state.agent.lastChaseDay = state.dayInt
        news(reason == .ring ? LS("追捕者在{0}街头发现了灯塔", city) : LS("{0}的安全屋外停满了警车", city), .bad)
    }

    /// 玩家选好了出口和路线（exitID = nil 表示时间到了，原地躲藏）
    mutating func resolveChase(exitID: Int?, detour: Bool) {
        guard var ch = state.chase, ch.result == nil else { return }
        let d = chaseDef
        let exit = exitID.flatMap { id in ch.exits.first { $0.id == id } }
        let route = exit?.routes.first { $0.detour == detour } ?? exit?.routes.first
        let risk = route?.risk ?? clampRisk(d.hideRisk + chaseBaseRisk(ch.country) * 0.5)
        let escaped = !state.rng.chance(risk)
        let city = ch.city

        if escaped {
            var text = ""
            let kind = exit?.kind ?? "hide"
            switch kind {
            case "safehouse":
                if let id = exit?.houseID, let h = state.safehouses.first(where: { $0.id == id }) {
                    state.agent.location = h.country
                    state.agent.houseID = h.id
                    text = LS("灯塔穿过几条小巷，躲进了{0}。", houseName(h))
                }
                addExposure(6)
            case "metro":
                // 留在这个国家，但不在安全屋里了；有别的安全屋就慢慢摸过去
                let h = state.safehouses.first { $0.country == ch.country }
                state.agent.houseID = h?.id
                text = LS("灯塔换了三次线，在人潮里消失了。")
                addExposure(10)
            case "port", "airport", "highway":
                let dest = exit?.dest ?? ch.country
                state.agent.location = dest
                state.agent.houseID = state.safehouses.first { $0.country == dest }?.id
                let how = kind == "port" ? LS("混上一艘货船") : kind == "airport" ? LS("用备用护照登机") : LS("开上高速冲过边境")
                text = LS("灯塔{0}，到了{1}。", how, name(dest))
                addExposure(kind == "airport" ? 15 : 8)
                state.enforcement = min(100, state.enforcement + 1 * difficulty.enforcementScale)
            default:
                text = LS("灯塔躲在一栋旧楼的天台水箱后面，等到天亮，搜捕的人走了。")
                addExposure(12)
            }
            // 甩掉追捕：包围圈重新撒开
            if state.agent.huntLevel >= 2 {
                state.agent.huntCenter = agentPoint
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, max(state.agent.huntRadius, 0) + d.escapeRadiusKm)
            }
            state.agent.escapes += 1
            if risk >= 0.5 { state.ex.stats.bigEscapes += 1 }
            gainReputation(1)
            ch.result = ChaseResult(escaped: true, title: LS("甩掉了"), text: text, exitID: exit?.id, detour: detour)
            news(LS("灯塔在{0}的追击中脱身", city), .good)
        } else {
            let fatal = ch.reason == .ring || state.agent.huntLevel >= 2
            if fatal && state.invincible != true {
                ch.captured = true
                ch.result = ChaseResult(escaped: false, title: LS("被捕了"), text: LS("{0}认出了灯塔。手铐落下的时候，城市还没醒。", route?.blocked == true ? LS("路障后面的人") : LS("便衣")),
                                        exitID: exit?.id, detour: detour)
            } else {
                // 只是警察突袭：没被认出来，但身份废了，丢了一笔钱
                let loss = max(0, state.cash) * d.raidCashLoss
                state.cash -= loss
                if let id = state.agent.identity {
                    state.agent.burned[id] = state.dayInt + Int(cfg.identityRules.burnDays)
                    state.agent.identity = nil
                    state.agent.exposure = 0
                    state.ex.stats.everBurned = true
                }
                state.enforcement = min(100, state.enforcement + 3 * difficulty.enforcementScale)
                if let h = state.safehouses.first(where: { $0.country != ch.country }) ?? state.safehouses.first {
                    state.agent.location = h.country
                    state.agent.houseID = h.id
                }
                ch.result = ChaseResult(escaped: true, title: LS("勉强脱身"), text: LS("灯塔被拦下又趁乱跑掉，护照和 {0} 都留在了现场。身份暴露了。", Money.format(loss)),
                                        exitID: exit?.id, detour: detour)
                news(LS("灯塔在{0}差点被抓，掩护身份暴露了", city), .bad)
            }
        }
        state.chase = ch
    }

    /// 追击画面播完，回到地图（被捕的话这局结束）
    mutating func endChase() {
        guard let ch = state.chase, ch.result != nil else { return }
        state.chase = nil
        if ch.captured {
            news(LS("灯塔在{0}被捕了", ch.city), .bad)
            finish(.lostCaptured)
        }
    }

    /// 自动选路线：风险最低的那一条（旁观模式和测试用）
    func safestChaseChoice() -> (exitID: Int?, detour: Bool) {
        guard let ch = state.chase else { return (nil, false) }
        var best: (Int?, Bool, Double) = (nil, false, 2)
        for e in ch.exits { for r in e.routes where r.risk < best.2 { best = (e.id, r.detour, r.risk) } }
        return (best.0, best.1)
    }
}

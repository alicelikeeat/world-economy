import Foundation

// MARK: - 海上航线：0.5° 网格上的 A* 寻路
// 网格 720×360，1 = 陆地或海冰。经度方向首尾相连（可以横跨太平洋）。
// 关闭海峡或运河时，把它的网格格子当成陆地重新寻路。

final class SeaRouter {
    private let w: Int
    private let h: Int
    private let baseGrid: [UInt8]
    private let coast: [UInt8]          // 离陆地的距离（0、1、2、3+）
    private let rowCos: [Float]
    private let chokepoints: [String: [Int]]
    private let ports: [String: (Int, Int)]
    private var cache: [String: [GeoPoint]] = [:]
    private let lock = NSLock()

    init(world: WorldData) {
        w = world.gridWidth; h = world.gridHeight
        baseGrid = world.seaGrid
        ports = world.portCells
        var cp: [String: [Int]] = [:]
        for c in world.chokepoints { cp[c.id] = c.cells.compactMap { $0.count == 2 ? $0[1] * world.gridWidth + $0[0] : nil } }
        chokepoints = cp
        rowCos = (0..<world.gridHeight).map { y in
            let lat = 90 - (Double(y) + 0.5) * 180 / Double(world.gridHeight)
            return Float(max(0.05, cos(lat * .pi / 180)))
        }
        // 广度优先算出每个海格离陆地多远，用来让航线稍微离岸
        var dist = [UInt8](repeating: 3, count: w * h)
        var queue: [Int] = []
        for i in 0..<(w * h) where baseGrid[i] == 1 { dist[i] = 0; queue.append(i) }
        var head = 0
        let ww = w, hh = h
        while head < queue.count {
            let i = queue[head]; head += 1
            let d = dist[i]
            if d >= 2 { continue }
            let x = i % ww, y = i / ww
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let ny = y + dy
                if ny < 0 || ny >= hh { continue }
                let nx = (x + dx + ww) % ww
                let j = ny * ww + nx
                if dist[j] > d + 1 { dist[j] = d + 1; queue.append(j) }
            }
        }
        coast = dist
    }

    func hasPort(_ countryID: String) -> Bool { ports[countryID] != nil }

    /// 两国港口之间的海上航线（网格中心点序列，已拉直）。找不到时返回 nil。
    func route(from a: String, to b: String, closed: Set<String>) -> [GeoPoint]? {
        let key = "\(a)>\(b)|" + closed.sorted().joined(separator: ",")
        lock.lock()
        if let c = cache[key] { lock.unlock(); return c }
        lock.unlock()
        guard let pa = ports[a], let pb = ports[b] else { return nil }
        var grid = baseGrid
        for id in closed { for i in chokepoints[id] ?? [] where i >= 0 && i < grid.count { grid[i] = 1 } }
        guard let cells = astar(grid: grid, start: pa.1 * w + pa.0, goal: pb.1 * w + pb.0) else { return nil }
        let pulled = stringPull(cells, grid: grid)
        let pts = pulled.map(cellCenter)
        lock.lock(); cache[key] = pts; lock.unlock()
        return pts
    }

    /// 这条航线经过哪些海峡（用来判断海峡关闭时要不要改道）
    func chokepointsOn(_ path: [GeoPoint]) -> Set<String> {
        var cells = Set<Int>()
        for p in densify(path, maxStepDeg: 0.25) {
            let x = min(w - 1, max(0, Int((p.lon + 180) / 360 * Double(w))))
            let y = min(h - 1, max(0, Int((90 - p.lat) / 180 * Double(h))))
            for dy in -1...1 { for dx in -1...1 {
                let ny = y + dy; if ny < 0 || ny >= h { continue }
                cells.insert(ny * w + (x + dx + w) % w)
            } }
        }
        var out = Set<String>()
        for (id, cs) in chokepoints where cs.contains(where: { cells.contains($0) }) { out.insert(id) }
        return out
    }

    private func cellCenter(_ i: Int) -> GeoPoint {
        let x = i % w, y = i / w
        return GeoPoint(lat: 90 - (Double(y) + 0.5) * 180 / Double(h), lon: -180 + (Double(x) + 0.5) * 360 / Double(w))
    }

    // MARK: A*

    private func astar(grid: [UInt8], start: Int, goal: Int) -> [Int]? {
        let n = w * h
        guard start >= 0, start < n, goal >= 0, goal < n else { return nil }
        var g = [Float](repeating: .infinity, count: n)
        var came = [Int32](repeating: -1, count: n)
        var closed = [Bool](repeating: false, count: n)
        var heap = MinHeap()
        let gx = goal % w, gy = goal / w
        let goalVec = unitVector(gx, gy)
        let cellsPerRadian = Float(h) / Float.pi

        func heuristic(_ i: Int) -> Float {
            let v = unitVector(i % w, i / w)
            let d = max(-1, min(1, v.0 * goalVec.0 + v.1 * goalVec.1 + v.2 * goalVec.2))
            return acos(d) * cellsPerRadian * 0.98
        }

        g[start] = 0
        heap.push(heuristic(start), start)
        let dirs: [(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]
        var expansions = 0
        while let (_, cur) = heap.pop() {
            if cur == goal { break }
            if closed[cur] { continue }
            closed[cur] = true
            expansions += 1
            if expansions > 400_000 { return nil }
            let x = cur % w, y = cur / w
            let cg = g[cur]
            for (dx, dy) in dirs {
                let ny = y + dy
                if ny < 0 || ny >= h { continue }
                let nx = (x + dx + w) % w
                let j = ny * w + nx
                if grid[j] == 1 && j != goal { continue }
                if dx != 0 && dy != 0 {
                    // 斜着走时不能穿过两块陆地的夹角
                    let a = y * w + nx, b = ny * w + x
                    if grid[a] == 1 || grid[b] == 1 { continue }
                }
                let c = rowCos[ny]
                var step = (Float(dx * dx) * c * c + Float(dy * dy)).squareRoot()
                switch coast[j] {
                case 1: step *= 1.12
                case 2: step *= 1.05
                default: break
                }
                let ng = cg + step
                if ng < g[j] {
                    g[j] = ng
                    came[j] = Int32(cur)
                    heap.push(ng + heuristic(j), j)
                }
            }
        }
        guard came[goal] >= 0 || start == goal else { return nil }
        var path = [goal]
        var c = goal
        while c != start {
            let p = Int(came[c])
            if p < 0 { return nil }
            path.append(p); c = p
        }
        return path.reversed()
    }

    private func unitVector(_ x: Int, _ y: Int) -> (Float, Float, Float) {
        let lat = (90 - (Float(y) + 0.5) * 180 / Float(h)) * .pi / 180
        let lon = (-180 + (Float(x) + 0.5) * 360 / Float(w)) * .pi / 180
        return (cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
    }

    // MARK: 拉直锯齿

    private func stringPull(_ cells: [Int], grid: [UInt8]) -> [Int] {
        guard cells.count > 2 else { return cells }
        var out = [cells[0]]
        var i = 0
        while i < cells.count - 1 {
            var best = i + 1
            var j = min(cells.count - 1, i + 80)
            while j > i + 1 {
                if lineOfSight(cells[i], cells[j], grid: grid) { best = j; break }
                j -= 1
            }
            out.append(cells[best])
            i = best
        }
        return out
    }

    private func lineOfSight(_ a: Int, _ b: Int, grid: [UInt8]) -> Bool {
        let ax = a % w, ay = a / w
        let bx = b % w, by = b / w
        var dx = bx - ax
        if dx > w / 2 { dx -= w } else if dx < -w / 2 { dx += w }
        let dy = by - ay
        let steps = max(abs(dx), abs(dy)) * 2
        if steps == 0 { return true }
        for s in 1..<steps {
            let t = Float(s) / Float(steps)
            let x = (Int((Float(ax) + Float(dx) * t).rounded()) % w + w) % w
            let y = Int((Float(ay) + Float(dy) * t).rounded())
            if y < 0 || y >= h { return false }
            if grid[y * w + x] == 1 { return false }
        }
        return true
    }
}

/// 把折线加密，相邻点之间不超过 maxStepDeg 度（跨越 180° 经线时走短的那边）
func densify(_ pts: [GeoPoint], maxStepDeg: Double) -> [GeoPoint] {
    guard pts.count > 1 else { return pts }
    var out: [GeoPoint] = [pts[0]]
    for i in 1..<pts.count {
        let a = pts[i - 1], b = pts[i]
        var dlon = b.lon - a.lon
        if dlon > 180 { dlon -= 360 } else if dlon < -180 { dlon += 360 }
        let dlat = b.lat - a.lat
        let n = max(1, Int((max(abs(dlon), abs(dlat)) / maxStepDeg).rounded(.up)))
        for k in 1...n {
            let t = Double(k) / Double(n)
            var lon = a.lon + dlon * t
            if lon > 180 { lon -= 360 } else if lon < -180 { lon += 360 }
            out.append(GeoPoint(lat: a.lat + dlat * t, lon: lon))
        }
    }
    return out
}

/// 简单的二叉最小堆
struct MinHeap {
    private var keys: [Float] = []
    private var vals: [Int] = []

    mutating func push(_ k: Float, _ v: Int) {
        keys.append(k); vals.append(v)
        var i = keys.count - 1
        while i > 0 {
            let p = (i - 1) / 2
            if keys[p] <= keys[i] { break }
            keys.swapAt(p, i); vals.swapAt(p, i); i = p
        }
    }

    mutating func pop() -> (Float, Int)? {
        guard !keys.isEmpty else { return nil }
        let top = (keys[0], vals[0])
        let lastK = keys.removeLast(), lastV = vals.removeLast()
        if !keys.isEmpty {
            keys[0] = lastK; vals[0] = lastV
            var i = 0
            let n = keys.count
            while true {
                let l = 2 * i + 1, r = l + 1
                var m = i
                if l < n && keys[l] < keys[m] { m = l }
                if r < n && keys[r] < keys[m] { m = r }
                if m == i { break }
                keys.swapAt(m, i); vals.swapAt(m, i); i = m
            }
        }
        return top
    }
}

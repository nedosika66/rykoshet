import CoreGraphics

/// Власний генератор випадкових чисел: одне зерно завжди дає той самий рівень.
struct Dice {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 &+ 0x1234567 }

    private mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func int(_ lo: Int, _ hi: Int) -> Int { hi <= lo ? lo : lo + Int(next() % UInt64(hi - lo + 1)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() % 10_000) < p * 10_000 }
    mutating func pick<T>(_ a: [T]) -> T { a[int(0, a.count - 1)] }
    mutating func shuffle<T>(_ a: [T]) -> [T] {
        var a = a
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, int(0, i)) }
        return a
    }
}

/// Десять локацій: розділи кампанії та набір для нескінченного режиму.
enum Place: Int, CaseIterable {
    case flats, street, office, park, club, parking, hospital, port, metro, roofs

    enum Layout { case rooms, wards, street, park, parking, port, metro, roofs }

    var name: String {
        switch self {
        case .flats: return "КВАРТИРИ"
        case .street: return "ВУЛИЦЯ"
        case .office: return "ОФІС"
        case .park: return "ПАРК"
        case .club: return "КЛУБ"
        case .parking: return "ПАРКІНГ"
        case .hospital: return "ЛІКАРНЯ"
        case .port: return "ПОРТ"
        case .metro: return "МЕТРО"
        case .roofs: return "ДАХИ"
        }
    }

    var layout: Layout {
        switch self {
        case .flats, .office, .club: return .rooms
        case .hospital: return .wards
        case .street: return .street
        case .park: return .park
        case .parking: return .parking
        case .port: return .port
        case .metro: return .metro
        case .roofs: return .roofs
        }
    }

    var music: String { ["floor1", "floor2", "floor3"][rawValue % 3] }
    var isOutdoor: Bool { [.street, .park, .port, .roofs].contains(self) }

    var boss: BossTraits {
        switch self {
        case .flats: return BossTraits(name: "КОМЕНДАНТ", health: 3, moves: [.volley], speed: 0.85)
        case .street: return BossTraits(name: "ТАКСИСТ", health: 4, moves: [.charge, .charge, .volley], speed: 1)
        case .office: return BossTraits(name: "ДИРЕКТОР", health: 4, moves: [.volley, .summon], speed: 0.9)
        case .park: return BossTraits(name: "ЛІСНИК", health: 5, moves: [.charge, .ring], speed: 1)
        case .club: return BossTraits(name: "ВЛАСНИК", health: 5, moves: [.volley, .charge], speed: 1)
        case .parking: return BossTraits(name: "МЕХАНІК", health: 5, moves: [.ring, .volley], speed: 1.05)
        case .hospital: return BossTraits(name: "ГОЛОВЛІКАР", health: 5, moves: [.summon, .charge], speed: 1.05)
        case .port: return BossTraits(name: "КАПІТАН", health: 6, moves: [.volley, .charge, .ring], speed: 1.05)
        case .metro: return BossTraits(name: "МАШИНІСТ", health: 6, moves: [.charge, .charge, .summon], speed: 1.15)
        case .roofs: return BossTraits(name: "ХАЗЯЇН МІСТА", health: 8, moves: [.volley, .ring, .charge, .summon], speed: 1.15)
        }
    }
}

enum Campaign {
    static let chapterSize = 5
    static let count = Place.allCases.count * chapterSize

    static func place(_ level: Int) -> Place { Place.allCases[(level - 1) / chapterSize % Place.allCases.count] }
    static func isBoss(_ level: Int) -> Bool { level % chapterSize == 0 }
    static func threat(_ level: Int) -> Double { Double(level - 1) / Double(count - 1) }

    static func plan(_ level: Int) -> FloorPlan {
        switch level {
        case 1: return handmade[0]
        case 11: return handmade[1]
        case 25: return handmade[2]
        default: return Builder.build(place(level), stage: level, boss: isBoss(level), seed: UInt64(level) * 7919)
        }
    }
}

enum Endless {
    /// Локації йдуть «колодою»: усі десять по разу, потім нова колода.
    static func place(_ depth: Int, seed: UInt64) -> Place {
        let size = Place.allCases.count
        var dice = Dice(seed &+ UInt64((depth - 1) / size) &* 101)
        return dice.shuffle(Place.allCases)[(depth - 1) % size]
    }

    static func isBoss(_ depth: Int) -> Bool { depth % 5 == 0 }
    /// Складність наздоганяє кінець кампанії приблизно на 25-му поверсі.
    static func stage(_ depth: Int) -> Int { min(Campaign.count, 2 * depth - 1) }

    static func plan(_ depth: Int, seed: UInt64) -> FloorPlan {
        Builder.build(place(depth, seed: seed), stage: stage(depth), boss: isBoss(depth), seed: seed &+ UInt64(depth) &* 6007)
    }
}

/// Складає рівень на сітці символів тими самими позначками, що й карти в Levels.swift.
struct Builder {
    private struct Area { var x0: Int, y0: Int, x1: Int, y1: Int
        var w: Int { x1 - x0 + 1 }
        var h: Int { y1 - y0 + 1 }
    }

    private static let open: Set<Character> = [".", "*", "+", "S", "@", "b", "p", "s", "X", "r", "g", "k"]

    private let place: Place
    private let stage: Int
    private let boss: Bool
    private var dice: Dice
    private var cols = 0
    private var rows = 0
    private var g: [[Character]] = []
    private var ground: [[Int]] = []
    private var rugs: [Rug] = []
    private var rooms: [Area] = []
    private var start = (c: 1, r: 1)

    static func build(_ place: Place, stage: Int, boss: Bool, seed: UInt64) -> FloorPlan {
        for attempt in 0..<40 {
            var b = Builder(place, stage, boss, Dice(seed &+ UInt64(attempt) &* 15485863))
            if let plan = b.make() { return plan }
        }
        return handmade[boss ? 2 : 0]
    }

    private init(_ place: Place, _ stage: Int, _ boss: Bool, _ dice: Dice) {
        self.place = place
        self.stage = stage
        self.boss = boss
        self.dice = dice
    }

    // MARK: Полотно

    private mutating func canvas(_ c: Int, _ r: Int, _ fill: Character) {
        cols = c
        rows = r
        g = Array(repeating: Array(repeating: fill, count: c), count: r)
        ground = Array(repeating: Array(repeating: -1, count: c), count: r)
    }

    private func inside(_ c: Int, _ r: Int) -> Bool { c >= 0 && r >= 0 && c < cols && r < rows }
    private func at(_ c: Int, _ r: Int) -> Character { inside(c, r) ? g[r][c] : "#" }

    private mutating func fill(_ a: Area, _ ch: Character) {
        guard a.w > 0, a.h > 0, a.x1 >= 0, a.y1 >= 0, a.x0 < cols, a.y0 < rows else { return }
        for r in max(0, a.y0)...min(rows - 1, a.y1) { for c in max(0, a.x0)...min(cols - 1, a.x1) { g[r][c] = ch } }
    }

    private mutating func paint(_ a: Area, _ style: Int) {
        guard a.w > 0, a.h > 0, a.x1 >= 0, a.y1 >= 0, a.x0 < cols, a.y0 < rows else { return }
        for r in max(0, a.y0)...min(rows - 1, a.y1) { for c in max(0, a.x0)...min(cols - 1, a.x1) { ground[r][c] = style } }
    }

    private mutating func border(_ ch: Character) {
        for c in 0..<cols { g[0][c] = ch; g[rows - 1][c] = ch }
        for r in 0..<rows { g[r][0] = ch; g[r][cols - 1] = ch }
    }

    /// Відстані кроками від клітинки; -1 означає, що дійти не можна.
    private func distances(_ c: Int, _ r: Int) -> [Int] {
        var d = Array(repeating: -1, count: cols * rows)
        guard inside(c, r), Builder.open.contains(g[r][c]) else { return d }
        var queue = [r * cols + c], head = 0
        d[queue[0]] = 0
        while head < queue.count {
            let k = queue[head]
            head += 1
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let x = k % cols + dc, y = k / cols + dr
                guard inside(x, y), d[y * cols + x] < 0, Builder.open.contains(g[y][x]) else { continue }
                d[y * cols + x] = d[k] + 1
                queue.append(y * cols + x)
            }
        }
        return d
    }

    /// Чи лишаються всі вільні клітинки одним цілим.
    private func isConnected() -> Bool {
        var first: (Int, Int)?
        var total = 0
        for r in 0..<rows { for c in 0..<cols where Builder.open.contains(g[r][c]) {
            total += 1
            if first == nil { first = (c, r) }
        } }
        guard let first else { return false }
        return distances(first.0, first.1).filter { $0 >= 0 }.count == total
    }

    /// Ставить предмет, лише якщо він нічого не перегороджує.
    @discardableResult
    private mutating func put(_ ch: Character, _ c: Int, _ r: Int) -> Bool {
        guard let kind = PropKind.all[ch] else { return false }
        for y in r..<r + kind.rows { for x in c..<c + kind.cols {
            guard inside(x, y), g[y][x] == "." || g[y][x] == "*" else { return false }
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where "+S@".contains(at(x + dc, y + dr)) { return false }
        } }
        let before = g
        for y in r..<r + kind.rows { for x in c..<c + kind.cols { g[y][x] = ch } }
        if isConnected() { return true }
        g = before
        return false
    }

    /// Розкидає предмети в межах ділянки; `hug` тулить їх до стін.
    private mutating func scatter(_ ch: Character, _ count: Int, _ a: Area, hug: Bool = false) {
        guard let kind = PropKind.all[ch], a.w >= kind.cols, a.h >= kind.rows else { return }
        var left = count
        for _ in 0..<count * 14 where left > 0 {
            let c = dice.int(a.x0, a.x1 - kind.cols + 1), r = dice.int(a.y0, a.y1 - kind.rows + 1)
            if hug {
                let sides = [at(c - 1, r), at(c + kind.cols, r), at(c, r - 1), at(c, r + kind.rows)]
                if !sides.contains(where: { "#123".contains($0) }) { continue }
            }
            if put(ch, c, r) { left -= 1 }
        }
    }

    private mutating func rug(_ a: Area) {
        guard a.w >= 5, a.h >= 5 else { return }
        let w = min(6, a.w - 2), h = min(4, a.h - 2)
        rugs.append(Rug(col: a.x0 + (a.w - w) / 2, row: a.y0 + (a.h - h) / 2, width: w, height: h, art: dice.pick(["rug", "rugb"])))
    }

    // MARK: Приміщення

    private mutating func wall(_ a: Area) { fill(a, "#") }

    /// Прорубує двері завширшки 2 клітинки в стіні між двома вільними боками.
    private mutating func door(_ a: Area, upright: Bool, count: Int, glass: Bool = false) {
        var spots: [(Int, Int)] = []
        let length = upright ? a.h : a.w
        for i in 0..<max(0, length - 1) {
            let c = upright ? a.x0 : a.x0 + i, r = upright ? a.y0 + i : a.y0
            let free = (0...1).allSatisfy { k in
                let x = upright ? c : c + k, y = upright ? r + k : r
                return at(x, y) == "#" && (upright ? at(x - 1, y) == "." && at(x + 1, y) == "." : at(x, y - 1) == "." && at(x, y + 1) == ".")
            }
            if free { spots.append((c, r)) }
        }
        let order = dice.shuffle(spots)
        var taken: [(Int, Int)] = []
        for s in order where taken.count < count && taken.allSatisfy({ abs($0.0 - s.0) + abs($0.1 - s.1) > 5 }) {
            taken.append(s)
            g[s.1][s.0] = "+"
            g[upright ? s.1 + 1 : s.1][upright ? s.0 : s.0 + 1] = "+"
        }
        guard glass else { return }
        for i in 1..<max(1, length - 1) {
            let c = upright ? a.x0 : a.x0 + i, r = upright ? a.y0 + i : a.y0
            let bare = upright ? at(c - 1, r) == "." && at(c + 1, r) == "." : at(c, r - 1) == "." && at(c, r + 1) == "."
            if at(c, r) == "#" && bare { g[r][c] = "=" }
        }
    }

    private mutating func split(_ a: Area, least: Int, most: Int, corridor: Bool, glass: Double) {
        let gap = corridor ? 4 : 1
        let canV = a.w >= least * 2 + gap, canH = a.h >= least * 2 + gap
        let small = a.w <= most && a.h <= most
        if (!canV && !canH) || (small && dice.chance(0.6)) {
            rooms.append(a)
            return
        }
        let vertical = canV && (!canH || a.w > a.h || (a.w == a.h && dice.chance(0.5)))
        let clear = dice.chance(glass)
        if vertical {
            let x = dice.int(a.x0 + least, a.x1 - least - gap + 1)
            wall(Area(x0: x, y0: a.y0, x1: x, y1: a.y1))
            if corridor { wall(Area(x0: x + 3, y0: a.y0, x1: x + 3, y1: a.y1)) }
            split(Area(x0: a.x0, y0: a.y0, x1: x - 1, y1: a.y1), least: least, most: most, corridor: false, glass: glass)
            split(Area(x0: x + gap, y0: a.y0, x1: a.x1, y1: a.y1), least: least, most: most, corridor: false, glass: glass)
            for k in corridor ? [x, x + 3] : [x] {
                door(Area(x0: k, y0: a.y0, x1: k, y1: a.y1), upright: true, count: corridor ? 3 : a.h > 11 ? 2 : 1, glass: clear)
            }
        } else {
            let y = dice.int(a.y0 + least, a.y1 - least - gap + 1)
            wall(Area(x0: a.x0, y0: y, x1: a.x1, y1: y))
            if corridor { wall(Area(x0: a.x0, y0: y + 3, x1: a.x1, y1: y + 3)) }
            split(Area(x0: a.x0, y0: a.y0, x1: a.x1, y1: y - 1), least: least, most: most, corridor: false, glass: glass)
            split(Area(x0: a.x0, y0: y + gap, x1: a.x1, y1: a.y1), least: least, most: most, corridor: false, glass: glass)
            for k in corridor ? [y, y + 3] : [y] {
                door(Area(x0: a.x0, y0: k, x1: a.x1, y1: k), upright: false, count: corridor ? 3 : a.w > 11 ? 2 : 1, glass: clear)
            }
        }
    }

    private mutating func indoor() {
        let grow = min(5, stage / 9)
        canvas(20 + dice.int(0, 2) + grow, 24 + dice.int(0, 3) + grow, ".")
        border("#")
        var a = Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2)
        let least = place == .club ? 6 : 5, most = place == .club ? 13 : 9
        if boss {
            // Арена для боса на всю ширину вгорі.
            let y = 12
            wall(Area(x0: 1, y0: y, x1: cols - 2, y1: y))
            rooms.append(Area(x0: 1, y0: 1, x1: cols - 2, y1: y - 1))
            a.y0 = y + 1
            split(a, least: least, most: most, corridor: false, glass: place == .office ? 0.5 : 0)
            door(Area(x0: 1, y0: y, x1: cols - 2, y1: y), upright: false, count: 2)
        } else {
            split(a, least: least, most: most, corridor: true, glass: place == .office ? 0.6 : 0)
        }
        for (i, room) in rooms.enumerated() { furnish(room, arena: boss && i == 0) }
    }

    private mutating func furnish(_ a: Area, arena: Bool) {
        let area = a.w * a.h
        if arena {
            rug(a)
            scatter(place == .club ? "V" : "C", 4, a, hug: true)
            scatter("o", 4, a, hug: true)
            return
        }
        switch place {
        case .flats:
            switch dice.int(0, 3) {
            case 0: scatter("B", 2, a, hug: true); rug(a); scatter("h", 1, a)
            case 1: rug(a); scatter("E", 1, a); scatter("T", 1, a); scatter("M", 1, a, hug: true); scatter("a", 2, a)
            case 2: scatter("K", 1, a, hug: true); scatter("T", 1, a); scatter("h", 3, a)
            default: scatter("C", 3, a, hug: true); scatter("D", 1, a); scatter("h", 1, a)
            }
            scatter("o", 2, a, hug: true)
        case .office:
            switch dice.int(0, 2) {
            case 0:
                for r in stride(from: a.y0 + 1, to: a.y1 - 1, by: 4) {
                    for c in stride(from: a.x0 + 1, to: a.x1 - 1, by: 5) where put("D", c, r) { put("h", c, r + 1) }
                }
            case 1: rug(a); scatter("F", 2, a, hug: true); scatter("T", 1, a); scatter("a", 2, a)
            default: scatter("R", max(3, area / 14), a, hug: true); scatter("D", 1, a); scatter("h", 1, a)
            }
            scatter("o", 2, a, hug: true)
        case .club:
            if area >= 60 && dice.chance(0.7) {
                for r in a.y0 + 2...a.y1 - 2 { for c in a.x0 + 2...a.x1 - 2 where g[r][c] == "." { g[r][c] = "*" } }
                scatter("V", 4, a, hug: true)
            } else if dice.chance(0.5) {
                scatter("U", 2, a); scatter("h", 4, a); scatter("C", 2, a, hug: true)
            } else {
                rug(a); scatter("I", 2, a, hug: true); scatter("T", 2, a); scatter("a", 2, a)
            }
            scatter("o", 2, a, hug: true)
        default: break
        }
    }

    /// Лікарня: довгі коридори та ряди однакових палат обабіч.
    private mutating func wards() {
        let deep = 6, hall = 3, count = 3 + min(2, stage / 18)
        let wide = 5 + dice.int(0, 1)
        canvas(deep * 2 + hall + 4 + dice.int(0, 2), boss ? count * (wide + 1) + 13 : count * (wide + 1) + 8, ".")
        border("#")
        let left = deep + 1, right = cols - deep - 2
        let top = boss ? 12 : 1, bottom = top + count * (wide + 1) - 1
        wall(Area(x0: left, y0: top, x1: left, y1: bottom))
        wall(Area(x0: right, y0: top, x1: right, y1: bottom))
        if boss { wall(Area(x0: 1, y0: top, x1: left, y1: top)); wall(Area(x0: right, y0: top, x1: cols - 2, y1: top)) }
        for side in 0...1 {
            let x0 = side == 0 ? 1 : right + 1, x1 = side == 0 ? left - 1 : cols - 2, edge = side == 0 ? left : right
            for i in 0..<count {
                let y0 = top + i * (wide + 1) + (boss ? 1 : 0), y1 = min(bottom - 1, y0 + wide - 1)
                wall(Area(x0: x0, y0: y1 + 1, x1: x1, y1: y1 + 1))
                let ward = Area(x0: x0, y0: y0, x1: x1, y1: y1)
                rooms.append(ward)
                door(Area(x0: edge, y0: y0, x1: edge, y1: y1), upright: true, count: 1, glass: dice.chance(0.4))
                paint(ward, 1 + (i + side) % 2)
                switch dice.int(0, 3) {
                case 0: scatter("R", 3, ward, hug: true); scatter("D", 1, ward); scatter("h", 1, ward)
                case 1: scatter("C", 3, ward, hug: true); scatter("T", 1, ward)
                default: scatter("H", 3, ward, hug: true); scatter("h", 1, ward)
                }
            }
        }
        wall(Area(x0: 1, y0: bottom, x1: left, y1: bottom))
        wall(Area(x0: right, y0: bottom, x1: cols - 2, y1: bottom))
        let lobby = Area(x0: 1, y0: bottom + 1, x1: cols - 2, y1: rows - 2)
        paint(lobby, 3)
        scatter("F", 2, lobby)
        scatter("o", 4, lobby, hug: true)
        if boss { scatter("R", 4, Area(x0: 1, y0: 1, x1: cols - 2, y1: top - 1), hug: true) }
    }

    // MARK: Просто неба

    private mutating func shed(_ a: Area, _ style: Int, props: [Character]) {
        wall(a)
        let inner = Area(x0: a.x0 + 1, y0: a.y0 + 1, x1: a.x1 - 1, y1: a.y1 - 1)
        fill(inner, ".")
        paint(a, style)
        rooms.append(inner)
        // Двоє дверей з різних боків, щоб не було глухого кута.
        let sides = dice.shuffle([Area(x0: a.x0, y0: a.y0, x1: a.x1, y1: a.y0), Area(x0: a.x0, y0: a.y1, x1: a.x1, y1: a.y1),
                                  Area(x0: a.x0, y0: a.y0, x1: a.x0, y1: a.y1), Area(x0: a.x1, y0: a.y0, x1: a.x1, y1: a.y1)])
        var doors = 0
        for s in sides where doors < 2 {
            let before = g
            door(s, upright: s.w == 1, count: 1)
            if before != g { doors += 1 }
        }
        for p in props { scatter(p, 1, inner, hug: true) }
    }

    private mutating func streets() {
        let grow = min(4, stage / 12)
        canvas(26 + dice.int(0, 2), 30 + dice.int(0, 3) + grow, ".")
        border("#")
        paint(Area(x0: 0, y0: 0, x1: cols - 1, y1: rows - 1), 0)
        let rx = dice.int(9, cols - 15), ry = dice.int(10, rows - 16)
        paint(Area(x0: rx, y0: 1, x1: rx + 5, y1: rows - 2), 1)
        paint(Area(x0: 1, y0: ry, x1: cols - 2, y1: ry + 5), 1)
        for r in 1..<rows - 1 where r < ry - 1 || r > ry + 6 { ground[r][rx + 2] = 2 }
        for c in 1..<cols - 1 where c < rx - 1 || c > rx + 6 { ground[ry + 2][c] = 3 }
        paint(Area(x0: rx, y0: ry - 1, x1: rx + 5, y1: ry - 1), 4)
        paint(Area(x0: rx, y0: ry + 6, x1: rx + 5, y1: ry + 6), 4)
        let blocks = [Area(x0: 1, y0: 1, x1: rx - 1, y1: ry - 1), Area(x0: rx + 6, y0: 1, x1: cols - 2, y1: ry - 1),
                      Area(x0: 1, y0: ry + 6, x1: rx - 1, y1: rows - 2), Area(x0: rx + 6, y0: ry + 6, x1: cols - 2, y1: rows - 2)]
        let square = dice.int(0, 3)
        for (i, b) in blocks.enumerated() {
            let lot = Area(x0: b.x0 + (b.x0 == 1 ? 0 : 2), y0: b.y0 + (b.y0 == 1 ? 0 : 2), x1: b.x1 - (b.x1 == cols - 2 ? 0 : 2), y1: b.y1 - (b.y1 == rows - 2 ? 0 : 2))
            if lot.w < 4 || lot.h < 4 { continue }
            if i == square {
                paint(lot, 6)
                scatter("Y", 2, lot); scatter("t", 3, lot); scatter("n", 2, lot)
            } else if lot.w >= 6 && lot.h >= 6 {
                shed(Area(x0: lot.x0 == 1 ? 0 : lot.x0, y0: lot.y0 == 1 ? 0 : lot.y0, x1: lot.x1 == cols - 2 ? cols - 1 : lot.x1,
                          y1: lot.y1 == rows - 2 ? rows - 1 : lot.y1), 5, props: dice.pick([["U", "h", "T", "C"], ["K", "T", "h", "o"], ["C", "C", "D", "h"]]))
            } else {
                wall(lot)
            }
        }
        scatter("c", 4, Area(x0: rx, y0: 2, x1: rx, y1: rows - 3))
        scatter("c", 4, Area(x0: rx + 5, y0: 2, x1: rx + 5, y1: rows - 3))
        scatter("d", 2, Area(x0: 2, y0: ry, x1: cols - 3, y1: ry))
        scatter("d", 2, Area(x0: 2, y0: ry + 5, x1: cols - 3, y1: ry + 5))
        for x in [rx - 1, rx + 6] { for r in stride(from: 3, to: rows - 3, by: 7) { put("l", x, r) } }
        scatter("m", 2 + stage / 20, Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2))
    }

    private mutating func garden() {
        let grow = min(4, stage / 12)
        canvas(26 + dice.int(0, 3), 30 + grow, ".")
        border("#")
        let all = Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2)
        paint(all, 0)
        // Ставок із нерівним берегом.
        let px = dice.int(7, cols - 8), py = dice.int(9, rows - 12), size = dice.int(2, 4)
        for r in py - size...py + size { for c in px - size - 1...px + size + 1 where inside(c, r) && all.x0 < c && c < all.x1 {
            let dx = Double(c - px) / (Double(size) + 1.2), dy = Double(r - py) / (Double(size) + 0.3)
            if dx * dx + dy * dy <= 1 { g[r][c] = "~" }
        } }
        // Дві звивисті доріжки.
        var c = cols / 2
        for r in 1..<rows - 1 {
            c = min(cols - 4, max(2, c + dice.int(-1, 1)))
            for x in c...c + 1 { ground[r][x] = 1 }
        }
        var r = rows / 2
        for c in 1..<cols - 1 {
            r = min(rows - 4, max(2, r + dice.int(-1, 1)))
            for y in r...r + 1 { ground[y][c] = 1 }
        }
        // Живоплоти: уривки стін, за якими можна сховатися.
        for _ in 0..<9 + stage / 8 {
            let before = g
            let flat = dice.chance(0.5), long = dice.int(3, 6)
            let x = dice.int(3, cols - 9), y = dice.int(3, rows - 9)
            let a = Area(x0: x, y0: y, x1: flat ? x + long : x, y1: flat ? y : y + long)
            fill(a, "#")
            for r in a.y0...a.y1 { for c in a.x0...a.x1 where before[r][c] == "~" { g[r][c] = "~" } }
            if !isConnected() { g = before }
        }
        scatter("Y", 9, all); scatter("t", 12, all); scatter("n", 5, all); scatter("l", 8, all); scatter("o", 5, all)
    }

    private mutating func garage() {
        let grow = min(4, stage / 12)
        canvas(24 + dice.int(0, 2), 29 + grow, ".")
        border("#")
        paint(Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2), 0)
        let all = Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2)
        let skip = boss ? 11 : 2
        for r in stride(from: skip, to: rows - 7, by: 6) {
            // Ряд паркомісць, два проїзди в кожному ряду.
            let gapA = dice.int(3, cols / 2 - 3), gapB = dice.int(cols / 2 + 1, cols - 6)
            for c in 2..<cols - 2 where abs(c - gapA) > 1 && abs(c - gapB) > 1 {
                for y in r...r + 1 { ground[y][c] = 1 }
                if c % 6 == 0 { put("O", c, r) } else if dice.chance(0.55) { put("c", c, r) }
            }
        }
        shed(Area(x0: 0, y0: rows - 7, x1: 6, y1: rows - 1), 2, props: ["D", "h", "R"])
        for _ in 0..<3 {
            let before = g
            let x = dice.int(4, cols - 8), y = dice.int(skip + 3, rows - 8)
            fill(Area(x0: x, y0: y, x1: x + 3, y1: y), "#")
            if !isConnected() || before[y][x...x + 3].contains(where: { $0 != "." }) { g = before }
        }
        scatter("m", 3 + stage / 16, all); scatter("C", 4, all, hug: true); scatter("l", 4, all)
    }

    private mutating func docks() {
        let grow = min(4, stage / 12)
        canvas(27 + dice.int(0, 2), 31 + grow, ".")
        border("#")
        let sea = 4, water = dice.chance(0.5)
        let yard = water ? Area(x0: sea, y0: 1, x1: cols - 2, y1: rows - 2) : Area(x0: 1, y0: 1, x1: cols - 1 - sea, y1: rows - 2)
        fill(water ? Area(x0: 0, y0: 0, x1: sea - 1, y1: rows - 1) : Area(x0: cols - sea, y0: 0, x1: cols - 1, y1: rows - 1), "~")
        paint(yard, 0)
        for r in 1..<rows - 1 { ground[r][water ? sea : cols - 1 - sea] = 1 }
        let skip = boss ? 11 : 2
        for r in stride(from: skip, to: rows - 7, by: 5) {
            var c = yard.x0 + 2
            while c < yard.x1 - 2 {
                switch dice.int(0, 5) {
                case 0, 1: put("W", c, r); c += dice.int(2, 3)
                case 2, 3: put("Z", c, r); if dice.chance(0.5) { put("Z", c, r + 1) }; c += dice.int(4, 5)
                case 4: put("C", c, r + 1); put("C", c + 1, r + 1); c += 4
                default: c += 2
                }
            }
        }
        shed(Area(x0: water ? cols - 8 : 0, y0: rows - 8, x1: water ? cols - 1 : 7, y1: rows - 1), 2, props: ["C", "C", "D", "R"])
        scatter("m", 4 + stage / 14, yard); scatter("l", 6, yard); scatter("C", 5, yard)
    }

    private mutating func station() {
        let grow = min(6, stage / 8)
        canvas(23, 34 + grow, ".")
        border("#")
        // Колії обабіч платформи, під кінцями службові кімнати.
        let left = Area(x0: 1, y0: 9, x1: 4, y1: rows - 9), right = Area(x0: cols - 5, y0: 9, x1: cols - 2, y1: rows - 9)
        paint(Area(x0: 1, y0: 1, x1: cols - 2, y1: rows - 2), 0)
        for t in [left, right] { paint(t, 1) }
        let platform = Area(x0: 5, y0: 9, x1: cols - 6, y1: rows - 9)
        for r in platform.y0...platform.y1 { ground[r][platform.x0] = 2; ground[r][platform.x1] = 2 }
        if boss {
            // Замість кімнат зверху відкрита зала з босом.
            scatter("o", 4, Area(x0: 1, y0: 1, x1: cols - 2, y1: 7), hug: true)
        } else {
            wall(Area(x0: 1, y0: 8, x1: cols - 2, y1: 8))
            split(Area(x0: 1, y0: 1, x1: cols - 2, y1: 7), least: 5, most: 9, corridor: false, glass: 0.3)
            door(Area(x0: 1, y0: 8, x1: cols - 2, y1: 8), upright: false, count: 3)
        }
        wall(Area(x0: 1, y0: rows - 8, x1: cols - 2, y1: rows - 8))
        door(Area(x0: 1, y0: rows - 8, x1: cols - 2, y1: rows - 8), upright: false, count: 3)
        for a in rooms {
            paint(a, 3)
            scatter(dice.pick(["R", "C", "F"]), 2, a, hug: true); scatter("D", 1, a); scatter("h", 1, a)
        }
        for t in [left, right] {
            var y = t.y0 + dice.int(1, 3)
            while y + 5 < t.y1 {
                if dice.chance(0.75) { put("J", t.x0 + 1, y) }
                y += dice.int(7, 9)
            }
        }
        for r in stride(from: platform.y0 + 2, to: platform.y1 - 1, by: 5) { put("O", platform.x0 + 3, r); put("O", platform.x1 - 3, r) }
        scatter("n", 4, platform); scatter("Q", 1, platform); scatter("m", 2, platform); scatter("o", 4, platform)
        scatter("F", 2, Area(x0: 1, y0: rows - 7, x1: cols - 2, y1: rows - 2), hug: true)
    }

    /// Кілька дахів над прірвою, з'єднані містками.
    private mutating func skyline() {
        let grow = min(4, stage / 12)
        canvas(26, 34 + grow, "~")
        let heights = [dice.int(10, 12), dice.int(8, 9)]
        let y1 = heights[0], y2 = y1 + 3, y3 = y2 + heights[1], y4 = y3 + 3
        var roofs = [Area(x0: dice.int(1, 3), y0: 1, x1: cols - dice.int(2, 4), y1: y1)]
        let cut = dice.int(10, 14)
        if dice.chance(0.6) {
            roofs.append(Area(x0: 1, y0: y2 + 1, x1: cut - 1, y1: y3))
            roofs.append(Area(x0: cut + 2, y0: y2 + 1, x1: cols - 2, y1: y3))
            fill(Area(x0: cut, y0: y2 + 3, x1: cut + 1, y1: y2 + 4), ".")
            ground[y2 + 3][cut] = 1
        } else {
            roofs.append(Area(x0: dice.int(1, 4), y0: y2 + 1, x1: cols - dice.int(2, 5), y1: y3))
        }
        roofs.append(Area(x0: dice.int(1, 4), y0: y4 + 1, x1: cols - dice.int(2, 5), y1: rows - 2))
        for (i, a) in roofs.enumerated() { fill(a, "."); paint(a, i % 2 == 0 ? 0 : 2) }
        for (from, to) in [(y1, y2), (y3, y4)] {
            for x in dice.shuffle([dice.int(5, 8), dice.int(cols - 9, cols - 7)]) {
                let bridge = Area(x0: x, y0: from + 1, x1: x + 1, y1: to)
                fill(bridge, ".")
                paint(bridge, 1)
            }
        }
        for (i, a) in roofs.enumerated() where a.w >= 9 && a.h >= 8 && !(boss && i == 0) {
            if dice.chance(0.6) { shed(Area(x0: a.x0 + 1, y0: a.y0 + 1, x1: a.x0 + 6, y1: a.y0 + 6), 3, props: ["R", "C"]) }
        }
        for (i, a) in roofs.enumerated() {
            let calm = boss && i == 0
            scatter("A", calm ? 1 : 2, a); scatter("v", calm ? 2 : 4, a); scatter("C", 2, a); scatter("l", 2, a)
            if !calm { scatter("m", 1 + stage / 25, a) }
        }
    }

    // MARK: Збирання

    private mutating func make() -> FloorPlan? {
        switch place.layout {
        case .rooms: indoor()
        case .wards: wards()
        case .street: streets()
        case .park: garden()
        case .parking: garage()
        case .port: docks()
        case .metro: station()
        case .roofs: skyline()
        }
        guard isConnected(), placeStart(), boss || placeExit(), placeEnemies(), isConnected() else { return nil }
        let look = Palette.of(place)
        placeSigns()
        let turn = place.isOutdoor || place.layout == .wards || place.layout == .metro || place == .parking ? 0 : stage % look.rooms.count
        return FloorPlan(name: place.name, wall: look.wall, neon: look.neon, hue: look.hue,
                         rooms: Array(look.rooms[turn...] + look.rooms[..<turn]), signs: look.signs, rugs: rugs, map: g.map { String($0) },
                         ground: ground.contains { $0.contains { $0 >= 0 } } ? ground.flatMap { $0 } : nil,
                         wallArt: look.wallArt, gapArt: look.gapArt, neonPower: look.neonPower, outdoor: place.isOutdoor,
                         rain: look.rain, boss: boss ? place.boss : nil)
    }

    private mutating func placeStart() -> Bool {
        var spots: [(Int, Int)] = []
        for r in (rows * 2 / 3)..<rows - 1 { for c in 1..<cols - 1 where g[r][c] == "." {
            let roomy = (-1...1).allSatisfy { y in (-1...1).allSatisfy { x in at(c + x, r + y) == "." } }
            if roomy && r >= rows - 6 { spots.append((c, r)) }
        } }
        guard !spots.isEmpty else { return false }
        let s = dice.pick(spots)
        start = (s.0, s.1)
        g[s.1][s.0] = "@"
        return true
    }

    private mutating func placeExit() -> Bool {
        let d = distances(start.c, start.r)
        var spots: [(Int, Int, Int)] = []
        for r in 1..<rows - 2 { for c in 1..<cols - 2 {
            let cells = [(c, r), (c + 1, r), (c, r + 1), (c + 1, r + 1)]
            guard cells.allSatisfy({ g[$0.1][$0.0] == "." && d[$0.1 * cols + $0.0] >= 0 }) else { continue }
            let nearDoor = (-1...2).contains { y in (-1...2).contains { x in at(c + x, r + y) == "+" } }
            if !nearDoor { spots.append((c, r, d[r * cols + c])) }
        } }
        let far = spots.map { $0.2 }.max() ?? 0
        guard far >= 14 else { return false }
        let e = dice.pick(spots.filter { $0.2 * 10 >= far * 8 })
        for y in 0...1 { for x in 0...1 { g[e.1 + y][e.0 + x] = "S" } }
        return true
    }

    private mutating func placeEnemies() -> Bool {
        let d = distances(start.c, start.r)
        var spots: [(Int, Int)] = []
        for r in 1..<rows - 1 { for c in 1..<cols - 1 where (g[r][c] == "." || g[r][c] == "*") && d[r * cols + c] >= 9 {
            if abs(c - start.c) + abs(r - start.r) >= 9 { spots.append((c, r)) }
        } }
        if boss {
            // Бос стоїть там, де навколо найбільше вільного місця.
            var best = (-1, 0, 0)
            for (c, r) in spots where d[r * cols + c] >= 14 {
                var free = 0
                for y in -3...3 { for x in -3...3 where ".*".contains(at(c + x, r + y)) { free += 1 } }
                if ".*".contains(at(c, r)) && free > best.0 { best = (free, c, r) }
            }
            guard best.0 >= 30 else { return false }
            g[best.2][best.1] = "X"
            spots.removeAll { abs($0.0 - best.1) + abs($0.1 - best.2) < 4 }
        }
        var bag: [Character] = ["b", "b"]
        let steps: [(Character, Int, Int)] = [("p", 2, 2), ("s", 6, 1), ("r", 8, 1), ("g", 16, 1), ("k", 26, 1)]
        for (ch, from, weight) in steps where stage >= from { bag += Array(repeating: ch, count: weight) }
        // Перший рівень нового типу обов'язково його показує.
        var queue = steps.filter { stage >= $0.1 && stage < $0.1 + 3 }.map { $0.0 }
        let count = (boss ? 3 : 5) + stage * (boss ? 5 : 9) / Campaign.count + dice.int(0, 1)
        var taken: [(Int, Int)] = []
        for s in dice.shuffle(spots) where taken.count < count {
            if taken.contains(where: { abs($0.0 - s.0) + abs($0.1 - s.1) < 4 }) { continue }
            taken.append(s)
            g[s.1][s.0] = queue.popLast() ?? dice.pick(bag)
        }
        return taken.count == count
    }

    /// Вивіски там, де під стіною вільно на три клітинки.
    private mutating func placeSigns() {
        var spots: [(Int, Int)] = []
        for r in 0..<rows - 1 { for c in 2..<max(3, cols - 2) {
            if (-2...2).allSatisfy({ at(c + $0, r) == "#" }) && (-1...1).allSatisfy({ ".*".contains(at(c + $0, r + 1)) }) { spots.append((c, r)) }
        } }
        var used: [(Int, Int)] = []
        for s in dice.shuffle(spots) where used.count < 3 {
            if used.contains(where: { abs($0.1 - s.1) < 3 && abs($0.0 - s.0) < 6 }) { continue }
            used.append(s)
            g[s.1][s.0] = Character(String(used.count))
        }
    }
}

/// Кольори й матеріали локацій. Порядок покриттів для просто неба відповідає індексам `ground`.
private struct Palette {
    let wall: Int, neon: Int, hue: Double
    let rooms: [RoomStyle]
    let signs: [(art: String, color: Int)]
    var wallArt = "pixel"
    var gapArt = ""
    var neonPower = 1.0
    var rain = false

    private static let pink = 0xFF32AA, cyan = 0x28E1FF, gold = 0xFFCD32, lime = 0x78FF78

    static func of(_ place: Place) -> Palette {
        func s(_ color: Int, _ floor: String) -> RoomStyle { RoomStyle(color: color, floor: "floor_" + floor) }
        switch place {
        case .flats:
            return Palette(wall: 0x32104F, neon: 0xFF3FB4, hue: 0.90,
                         rooms: [s(0xFF5FB2, "wood"), s(0x22CFC4, "carpet"), s(0x9A63F2, "stone"), s(0xFF8E6B, "check"), s(0x35DCD0, "check"), s(0xB06CFF, "wood")],
                         signs: [("sign_motel", pink), ("sign_1986", gold), ("sign_rooms", cyan)])
        case .street:
            return Palette(wall: 0x3A1F6B, neon: 0xFFB52E, hue: 0.72,
                         rooms: [s(0x7D6BD0, "check"), s(0x6E72C4, "road"), s(0x6E72C4, "line"), s(0x6E72C4, "lineh"), s(0x8084D6, "zebra"), s(0xFF6FA8, "wood"), s(0x3CCB8E, "grass")],
                         signs: [("sign_bar", pink), ("sign_taxi", gold), ("sign_coffee", cyan)], wallArt: "wall_brick", neonPower: 0.8, rain: true)
        case .office:
            return Palette(wall: 0x0E2C5C, neon: 0x2CE8FF, hue: 0.52,
                         rooms: [s(0x2FB9FF, "carpet"), s(0x19D6B4, "carpet"), s(0xFF6FB6, "check"), s(0x7C7BFF, "stone"), s(0x25D3D8, "carpet"), s(0x8F6BFF, "check")],
                         signs: [("sign_247", lime), ("sign_sale", pink), ("sign_office", cyan)])
        case .park:
            return Palette(wall: 0x1D8F62, neon: 0x9CFF6A, hue: 0.42, rooms: [s(0x2BB57A, "grass"), s(0xF2B46E, "sand")],
                         signs: [("sign_park", lime), ("sign_coffee", cyan), ("sign_cinema", pink)], wallArt: "wall_hedge", gapArt: "floor_water", neonPower: 0.35)
        case .club:
            return Palette(wall: 0x200A45, neon: 0xFFC83A, hue: 0.76,
                         rooms: [s(0xFF4C9F, "check"), s(0x5A6BFF, "stone"), s(0x1FCBC6, "wood"), s(0x8D4DF0, "stone"), s(0xE856D0, "carpet")],
                         signs: [("sign_vip", gold), ("sign_disco", cyan), ("sign_club", pink)])
        case .parking:
            return Palette(wall: 0x4A2A12, neon: 0xFF7A2E, hue: 0.06, rooms: [s(0xE59A5C, "asphalt"), s(0xF2B06A, "bay"), s(0x2CC7C9, "check")],
                         signs: [("sign_parking", cyan), ("sign_stop", pink), ("sign_247", lime)], wallArt: "wall_brick")
        case .hospital:
            return Palette(wall: 0x0F4A52, neon: 0x7DFFE0, hue: 0.47,
                         rooms: [s(0x5FC4B8, "check"), s(0x3DB3C9, "check"), s(0xE8709F, "check"), s(0x5C9FE0, "stone")],
                         signs: [("sign_hospital", cyan), ("sign_pharmacy", lime), ("sign_stop", pink)])
        case .port:
            return Palette(wall: 0x5A2230, neon: 0xFF5A4F, hue: 0.58, rooms: [s(0x5A7FC0, "stone"), s(0xFFC94A, "zebra"), s(0xE58A5A, "wood")],
                         signs: [("sign_dock", gold), ("sign_cargo", cyan), ("sign_stop", pink)], wallArt: "wall_brick", gapArt: "floor_water", neonPower: 0.7, rain: true)
        case .metro:
            return Palette(wall: 0x1C1640, neon: 0xB45CFF, hue: 0.80, rooms: [s(0xD6993C, "check"), s(0x6A5AA8, "bay"), s(0xFF5E7E, "zebra"), s(0x3FC7D6, "carpet")],
                         signs: [("sign_metro", pink), ("sign_track", gold), ("sign_coffee", cyan)])
        case .roofs:
            return Palette(wall: 0x33205E, neon: 0x3CF0FF, hue: 0.66, rooms: [s(0x7A86F0, "stone"), s(0xFFB648, "wood"), s(0xD070E8, "asphalt"), s(0x2FC9B8, "carpet")],
                         signs: [("sign_sky", cyan), ("sign_night", pink), ("sign_1986", gold)])
        }
    }
}

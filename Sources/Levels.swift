import CoreGraphics
import simd

struct Rug { let col: Int, row: Int, width: Int, height: Int, art: String }
struct RoomStyle { let color: Int, floor: String }

struct FloorPlan {
    let name: String
    let wall: Int
    let neon: Int
    let hue: Double
    /// Кімнати в порядку, в якому їх видно при читанні карти згори вниз.
    let rooms: [RoomStyle]
    /// Вивіски для цифр 1, 2, 3 на стінах.
    let signs: [(art: String, color: Int)]
    let rugs: [Rug]
    let map: [String]
    /// Покриття окремих клітинок (індекс у `rooms`), коли воно не залежить від кімнати.
    var ground: [Int]? = nil
    var wallArt = "pixel"
    /// Вода або прірва в клітинках ~; порожньо означає прірву.
    var gapArt = ""
    var neonPower = 1.0
    var outdoor = false
    var rain = false
    var boss: BossTraits? = nil
}

enum BossMove { case volley, charge, ring, summon }

struct BossTraits {
    let name: String
    let health: Int
    /// Прийоми по черзі, потім усе спочатку.
    let moves: [BossMove]
    let speed: Double
}

/*
 # стіна   + двері   = скло   . підлога   * танцпол   S вихід   1-3 вивіска   ~ вода чи прірва
 @ герой   b бита    p пістолет   s дробовик   r бігун   g щит   k снайпер   X бос
 B ліжко   E F I дивани   a крісло   T стіл   D робочий стіл   K кухня   U бар
 Q акваріум   M телевізор   o вазон   C ящик   h стілець   V колонка   R сервер
 H лікарняне ліжко   c d авто   t Y дерева   n лавка   l ліхтар   m бочка (вибухає)
 W Z контейнери   O колона   J вагон   v A вентиляція
*/
let handmade = [
    FloorPlan(
        name: "КВАРТИРИ", wall: 0x32104F, neon: 0xFF3FB4, hue: 0.90,
        rooms: [RoomStyle(color: 0xFF5FB2, floor: "floor_wood"), RoomStyle(color: 0x22CFC4, floor: "floor_carpet"),
                RoomStyle(color: 0x9A63F2, floor: "floor_stone"), RoomStyle(color: 0x35DCD0, floor: "floor_check"),
                RoomStyle(color: 0xFF78A8, floor: "floor_wood"), RoomStyle(color: 0xB06CFF, floor: "floor_check")],
        signs: [("sign_motel", 0xFF32AA), ("sign_1986", 0xFFCD32), ("sign_rooms", 0x28E1FF)],
        rugs: [Rug(col: 12, row: 4, width: 5, height: 3, art: "rug"), Rug(col: 3, row: 3, width: 3, height: 3, art: "rugb"),
               Rug(col: 12, row: 13, width: 4, height: 3, art: "rugb"), Rug(col: 8, row: 19, width: 6, height: 3, art: "rug")],
        map: [
            "#####1#########2######",
            "#Bo......#SS...MM...o#",
            "#B.......#SS.........#",
            "#........#.....b.....#",
            "#...b....#...EEE.....#",
            "#........#....T...a..#",
            "#CC...h..#...........#",
            "####++#######++#######",
            "#....................#",
            "#o.......p..........o#",
            "###++######3####++####",
            "#KKK...C#o..........B#",
            "#.......#...........B#",
            "#..T....#.....b......#",
            "#..h..b.#............#",
            "#.......#..DD.....T..#",
            "#o......#..h.....h...#",
            "###++########++#######",
            "#....................#",
            "#.EEE...........QQ...#",
            "#..T.................#",
            "#....................#",
            "#o........@.........o#",
            "######################"
        ]),
    FloorPlan(
        name: "ОФІС", wall: 0x0E2C5C, neon: 0x2CE8FF, hue: 0.52,
        rooms: [RoomStyle(color: 0x2FB9FF, floor: "floor_carpet"), RoomStyle(color: 0x19D6B4, floor: "floor_carpet"),
                RoomStyle(color: 0xFF6FB6, floor: "floor_check"), RoomStyle(color: 0x7C7BFF, floor: "floor_stone"),
                RoomStyle(color: 0x25D3D8, floor: "floor_carpet"), RoomStyle(color: 0x8F6BFF, floor: "floor_check")],
        signs: [("sign_247", 0x78FF78), ("sign_sale", 0xFF32AA), ("sign_office", 0x28E1FF)],
        rugs: [Rug(col: 2, row: 20, width: 6, height: 4, art: "rugb"), Rug(col: 13, row: 3, width: 4, height: 3, art: "rug")],
        map: [
            "#####1#######2##########",
            "#o..DD....=....DD.....R#",
            "#...h.....=....h......R#",
            "#.........=...........R#",
            "#....s....=......p.....#",
            "#..DD.....=..DD........#",
            "#..h......=..h....CC...#",
            "####++#######++#########",
            "#......................#",
            "#o..........b.........o#",
            "#####++######==++==#####",
            "#RR.......#............#",
            "#.........#..DD....DD..#",
            "#...p.....#..h.....h...#",
            "#.......CC#............#",
            "#.........+.....p......#",
            "#.DD......+............#",
            "#.h.......#..DD....DD..#",
            "#o........#..h.....h..o#",
            "####++###3######++######",
            "#......................#",
            "#..FFF............b....#",
            "#...T.......#####......#",
            "#...........#SS........#",
            "#...........#SS........#",
            "#....@......#####......#",
            "#o....................o#",
            "########################"
        ]),
    FloorPlan(
        name: "КЛУБ", wall: 0x200A45, neon: 0xFFC83A, hue: 0.76,
        rooms: [RoomStyle(color: 0xFF4C9F, floor: "floor_check"), RoomStyle(color: 0x5A6BFF, floor: "floor_stone"),
                RoomStyle(color: 0x1FCBC6, floor: "floor_wood"), RoomStyle(color: 0x8D4DF0, floor: "floor_stone"),
                RoomStyle(color: 0xE856D0, floor: "floor_carpet")],
        signs: [("sign_vip", 0xFFCD32), ("sign_disco", 0x28E1FF), ("sign_club", 0xFF32AA)],
        rugs: [Rug(col: 9, row: 2, width: 6, height: 5, art: "rugb"), Rug(col: 2, row: 24, width: 6, height: 3, art: "rugb")],
        map: [
            "###########1############",
            "#V.....o........o.....V#",
            "#......................#",
            "#..III............III..#",
            "#...T..............T...#",
            "#...........X..........#",
            "#......................#",
            "#.CC................CC.#",
            "#..b................b..#",
            "#V....................V#",
            "###########++###########",
            "#......................#",
            "#o.....p........s.....o#",
            "###++######2#####++#####",
            "#UUU...#VV..........VV.#",
            "#......#...********....#",
            "#.hhh..#...********....#",
            "#......#...*b****b*....#",
            "#..b...+...********....#",
            "#......+...********.p..#",
            "#UUU...#...********....#",
            "#o.....#V.............V#",
            "####++####3#####++######",
            "#......................#",
            "#..III..........aTa....#",
            "#...T.........CC.......#",
            "#......................#",
            "#o.........@..........o#",
            "########################"
        ], boss: Place.club.boss)
]

/// Опис меблів: низькі не заступають огляд, крихкі ламаються ривком.
struct PropKind {
    let art: String
    let cols: Int, rows: Int
    let inset: Double
    var tall = false
    var fragile = false
    /// Скільки розфарбувань має картинка.
    var variants = 0
    var explosive = false
    var glows = false

    static let all: [Character: PropKind] = [
        "B": PropKind(art: "bed", cols: 1, rows: 2, inset: 3),
        "E": PropKind(art: "sofa", cols: 3, rows: 1, inset: 4),
        "F": PropKind(art: "sofa3", cols: 3, rows: 1, inset: 6),
        "I": PropKind(art: "sofa2", cols: 3, rows: 1, inset: 4),
        "a": PropKind(art: "armchair", cols: 1, rows: 1, inset: 6, fragile: true),
        "T": PropKind(art: "table", cols: 1, rows: 1, inset: 3),
        "D": PropKind(art: "desk", cols: 2, rows: 1, inset: 7),
        "K": PropKind(art: "kitchen", cols: 3, rows: 1, inset: 1),
        "U": PropKind(art: "bar", cols: 3, rows: 1, inset: 2),
        "Q": PropKind(art: "aquarium", cols: 2, rows: 1, inset: 8, tall: true),
        "M": PropKind(art: "tv", cols: 2, rows: 1, inset: 14),
        "o": PropKind(art: "plant", cols: 1, rows: 1, inset: 9, fragile: true),
        "C": PropKind(art: "crate", cols: 1, rows: 1, inset: 4, tall: true),
        "h": PropKind(art: "chair", cols: 1, rows: 1, inset: 8, fragile: true),
        "V": PropKind(art: "speaker", cols: 1, rows: 1, inset: 2, tall: true),
        "R": PropKind(art: "rack", cols: 1, rows: 1, inset: 2, tall: true),
        "H": PropKind(art: "ward_bed", cols: 1, rows: 2, inset: 3),
        "c": PropKind(art: "car", cols: 1, rows: 2, inset: 5, variants: 4),
        "d": PropKind(art: "carh", cols: 2, rows: 1, inset: 5, variants: 4),
        "t": PropKind(art: "tree", cols: 1, rows: 1, inset: 5, tall: true),
        "Y": PropKind(art: "tree_big", cols: 2, rows: 2, inset: 5, tall: true),
        "n": PropKind(art: "bench", cols: 2, rows: 1, inset: 13),
        "l": PropKind(art: "lamp", cols: 1, rows: 1, inset: 14, glows: true),
        "m": PropKind(art: "barrel", cols: 1, rows: 1, inset: 7, fragile: true, explosive: true),
        "W": PropKind(art: "box", cols: 1, rows: 3, inset: 2, tall: true, variants: 3),
        "Z": PropKind(art: "boxh", cols: 3, rows: 1, inset: 2, tall: true, variants: 3),
        "O": PropKind(art: "column", cols: 1, rows: 1, inset: 5, tall: true),
        "J": PropKind(art: "train", cols: 2, rows: 5, inset: 3, tall: true),
        "v": PropKind(art: "vent", cols: 1, rows: 1, inset: 5),
        "A": PropKind(art: "cooler", cols: 2, rows: 2, inset: 4, tall: true)
    ]

    /// Менші предмети мають вужче тіло й по горизонталі.
    var side: Double { cols == 1 && rows == 1 ? inset : min(inset, 5) }
}

/// Перешкода з прямокутним тілом: двері, скло або меблі.
final class Thing {
    enum Kind { case door, glass, prop(PropKind) }
    enum State { case whole, open, broken }

    let kind: Kind
    let center: Vec
    let half: Vec
    let flat: Bool
    var state = State.whole

    init(kind: Kind, center: Vec, half: Vec, flat: Bool = true) {
        self.kind = kind
        self.center = center
        self.half = half
        self.flat = flat
    }

    var isDoor: Bool { if case .door = kind { return true } else { return false } }
    var isGlass: Bool { if case .glass = kind { return true } else { return false } }
    var prop: PropKind? { if case let .prop(p) = kind { return p } else { return nil } }
    var stopsSight: Bool { state == .whole && (isDoor || prop?.tall == true) }
    var stopsBullets: Bool { state == .whole && (isDoor || isGlass || prop?.tall == true || prop?.fragile == true) }
    /// Чи розлітається від ривка.
    var smashable: Bool { isDoor || isGlass || prop?.fragile == true }
}

struct Contact {
    let normal: Vec
    let depth: Double
    let thing: Thing?
}

/// Розібрана текстова карта з геометричними запитами.
final class Map {
    struct Spawn { let mark: Character, pos: Vec, room: Int }

    let plan: FloorPlan
    let cols: Int, rows: Int
    let size: Vec
    private(set) var walls: [Bool]
    private(set) var gaps: [Bool]
    private(set) var dance: [Bool]
    private(set) var roomOf: [Int]
    private(set) var roomCells: [[Int]] = []
    private(set) var things: [Thing] = []
    private(set) var spawns: [Spawn] = []
    private(set) var signs: [(index: Int, pos: Vec)] = []
    private(set) var start = Vec.zero
    private(set) var stairs: (center: Vec, half: Vec)?
    private var thingAt: [Thing?]

    init(_ plan: FloorPlan) {
        self.plan = plan
        let grid = plan.map.map(Array.init)
        rows = grid.count
        cols = grid[0].count
        size = Vec(Double(cols), Double(rows)) * Config.tile
        let count = rows * cols
        walls = Array(repeating: false, count: count)
        gaps = walls
        dance = walls
        roomOf = Array(repeating: -1, count: count)
        thingAt = Array(repeating: nil, count: count)

        func at(_ c: Int, _ r: Int) -> Character {
            r >= 0 && r < rows && c >= 0 && c < cols ? grid[r][c] : "#"
        }
        func solid(_ ch: Character) -> Bool { "#123+=~".contains(ch) }
        for r in 0..<rows {
            for c in 0..<cols {
                let i = r * cols + c, ch = grid[r][c], p = center(i)
                switch ch {
                case "#": walls[i] = true
                case "~": gaps[i] = true
                case "1", "2", "3":
                    walls[i] = true
                    signs.append((Int(String(ch))! - 1, p))
                case "*": dance[i] = true
                case "+", "=":
                    let flat = solid(at(c - 1, r)) && solid(at(c + 1, r))
                    let long = Config.tile / 2, thin = ch == "+" ? 5.5 : 4.5
                    add(Thing(kind: ch == "+" ? .door : .glass, center: p, half: flat ? Vec(long, thin) : Vec(thin, long), flat: flat), [i])
                case "S":
                    if stairs == nil {
                        stairs = (p + Vec(Config.tile / 2, -Config.tile / 2), Vec(Config.tile, Config.tile))
                    }
                case "@": start = p
                default:
                    guard let kind = PropKind.all[ch], thingAt[i] == nil else { break }
                    let w = Double(kind.cols), h = Double(kind.rows)
                    let mid = p + Vec(w - 1, 1 - h) * (Config.tile / 2)
                    var cells: [Int] = []
                    for y in 0..<kind.rows { for x in 0..<kind.cols { cells.append((r + y) * cols + c + x) } }
                    let half = Vec(w * Config.tile / 2 - kind.side, h * Config.tile / 2 - kind.inset)
                    add(Thing(kind: .prop(kind), center: mid, half: half), cells)
                }
            }
        }
        // Кімнати: заливка між стінами, дверима та склом.
        for i in 0..<count where !walls[i] && roomOf[i] < 0 && !solid(grid[i / cols][i % cols]) {
            var stack = [i], found: [Int] = []
            roomOf[i] = roomCells.count
            while let k = stack.popLast() {
                found.append(k)
                for n in [k - 1, k + 1, k - cols, k + cols] where roomOf[n] < 0 && !solid(grid[n / cols][n % cols]) {
                    roomOf[n] = roomCells.count
                    stack.append(n)
                }
            }
            roomCells.append(found)
        }
        for i in 0..<count {
            let ch = grid[i / cols][i % cols]
            if "bpsrgkX".contains(ch) { spawns.append(Spawn(mark: ch, pos: center(i), room: roomOf[i])) }
        }
    }

    private func add(_ t: Thing, _ cells: [Int]) {
        things.append(t)
        for i in cells { thingAt[i] = t }
    }

    func center(_ i: Int) -> Vec {
        Vec(Double(i % cols) + 0.5, Double(rows - i / cols) - 0.5) * Config.tile
    }

    func index(_ p: Vec) -> Int {
        let c = min(cols - 1, max(0, Int(p.x / Config.tile)))
        let r = min(rows - 1, max(0, rows - 1 - Int(p.y / Config.tile)))
        return r * cols + c
    }

    func isWall(_ i: Int) -> Bool { i < 0 || i >= walls.count || walls[i] }

    /// Покриття клітинки: власне або за номером кімнати.
    func style(_ i: Int) -> RoomStyle {
        if let own = plan.ground?[i], own >= 0 { return plan.rooms[own % plan.rooms.count] }
        var room = roomOf[i]
        if room < 0 { room = [i + cols, i - cols, i - 1, i + 1].first { !isWall($0) && roomOf[$0] >= 0 }.map { roomOf[$0] } ?? 0 }
        return plan.rooms[room % plan.rooms.count]
    }

    // MARK: Геометрія

    /// Найглибший дотик кола зі стінами та предметами, які пройшли фільтр.
    func contact(_ p: Vec, _ r: Double, _ counts: (Thing) -> Bool) -> Contact? {
        var best: Contact?
        func test(_ c: Vec, _ h: Vec, _ thing: Thing?) {
            let near = simd_clamp(p, c - h, c + h)
            let d = p - near
            let l = simd_length(d)
            var hit: Contact
            if l > 1e-6 {
                if l >= r { return }
                hit = Contact(normal: d / l, depth: r - l, thing: thing)
            } else {
                let off = p - c
                let deep = h - simd_abs(off)
                hit = deep.x < deep.y
                    ? Contact(normal: Vec(off.x < 0 ? -1 : 1, 0), depth: deep.x + r, thing: thing)
                    : Contact(normal: Vec(0, off.y < 0 ? -1 : 1), depth: deep.y + r, thing: thing)
            }
            if hit.depth > (best?.depth ?? 0) { best = hit }
        }
        let i = index(p), c = i % cols, row = i / cols
        for y in max(0, row - 1)...min(rows - 1, row + 1) {
            for x in max(0, c - 1)...min(cols - 1, c + 1) {
                let k = y * cols + x
                if walls[k] || gaps[k] {
                    test(center(k), Vec(repeating: Config.tile / 2), nil)
                } else if let t = thingAt[k], t.state == .whole, counts(t) {
                    test(t.center, t.half, t)
                }
            }
        }
        return best
    }

    /// Стіна або предмет точно в цій точці.
    func hit(_ p: Vec, _ counts: (Thing) -> Bool) -> (wall: Bool, thing: Thing?)? {
        let i = index(p)
        if walls[i] { return (true, nil) }
        if let t = thingAt[i], counts(t) {
            let d = simd_abs(p - t.center) - t.half
            if d.x <= 0 && d.y <= 0 { return (false, t) }
        }
        return nil
    }

    /// Відстань, яку проходить погляд, перш ніж щось його зупинить.
    func look(_ from: Vec, _ dir: Vec, _ limit: Double) -> Double {
        var d = 0.0
        while d < limit {
            if hit(from + dir * d, { $0.stopsSight }) != nil { return d }
            d += 7
        }
        return limit
    }

    func sees(_ a: Vec, _ b: Vec) -> Bool {
        let d = simd_distance(a, b)
        return look(a, (b - a).unit, d) >= d
    }

    func isClear(_ a: Vec, _ b: Vec, _ r: Double) -> Bool {
        let d = simd_distance(a, b), dir = (b - a).unit
        var t = 0.0
        while t < d {
            if contact(a + dir * t, r, { !$0.isDoor }) != nil { return false }
            t += 9
        }
        return contact(b, r, { !$0.isDoor }) == nil
    }

    func isOpen(_ i: Int) -> Bool {
        guard !isWall(i), !gaps[i] else { return false }
        guard let t = thingAt[i] else { return true }
        return t.isDoor || t.state == .broken
    }

    /// Найкоротший шлях клітинками (пошук у ширину), порожній, якщо дороги немає.
    func path(_ a: Vec, _ b: Vec) -> [Vec] {
        let from = index(a), to = index(b)
        guard from != to else { return [b] }
        var came = Array(repeating: -1, count: walls.count)
        came[to] = to
        var queue = [to], head = 0
        while head < queue.count && came[from] < 0 {
            let k = queue[head]
            head += 1
            for n in [k - 1, k + 1, k - cols, k + cols] where came.indices.contains(n) && came[n] < 0 && (n == from || isOpen(n)) {
                came[n] = k
                queue.append(n)
            }
        }
        guard came[from] >= 0 else { return [] }
        var out: [Vec] = [], k = from
        while k != to {
            k = came[k]
            out.append(center(k))
        }
        if isOpen(to) { out[out.count - 1] = b }
        return out
    }
}

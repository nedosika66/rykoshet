import Foundation

/// Збережений стан гравця. Пишеться на диск на початку кожного рівня та після перемоги.
struct Save: Codable {
    struct Run: Codable {
        var depth = 1
        var seed: UInt64
        var lives = Config.endlessLives
        var time = 0.0
        var upgrades: [String: Int] = [:]
    }

    /// Найдальший відкритий рівень кампанії та той, на якому гравець зупинився.
    var unlocked = 1
    var current = 1
    var finished = false
    /// З якими підсиленнями гравець почав кожен рівень.
    var loadouts: [Int: [String: Int]] = [:]
    var times: [Int: Double] = [:]
    var bestDepth = 0
    var run: Run?

    private static let key = "progress"
    static var shared: Save = {
        guard let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode(Save.self, from: data) else { return Save() }
        return saved
    }() {
        didSet { if let data = try? JSONEncoder().encode(shared) { UserDefaults.standard.set(data, forKey: key) } }
    }

    static func pack(_ u: [Upgrade: Int]) -> [String: Int] { Dictionary(uniqueKeysWithValues: u.map { ($0.key.rawValue, $0.value) }) }
    static func unpack(_ s: [String: Int]?) -> [Upgrade: Int] {
        var out: [Upgrade: Int] = [:]
        for (name, count) in s ?? [:] { if let u = Upgrade(rawValue: name) { out[u] = count } }
        return out
    }
}

/// Поточна гра: рівень кампанії або поверх нескінченного забігу.
enum Session {
    case campaign(Int)
    case endless

    private static var run: Save.Run { Save.shared.run ?? Save.Run(seed: 1) }

    var place: Place {
        switch self {
        case let .campaign(level): return Campaign.place(level)
        case .endless: return Endless.place(Session.run.depth, seed: Session.run.seed)
        }
    }

    var isBoss: Bool {
        switch self {
        case let .campaign(level): return Campaign.isBoss(level)
        case .endless: return Endless.isBoss(Session.run.depth)
        }
    }

    var plan: FloorPlan {
        switch self {
        case let .campaign(level): return Campaign.plan(level)
        case .endless: return Endless.plan(Session.run.depth, seed: Session.run.seed)
        }
    }

    var threat: Double {
        switch self {
        case let .campaign(level): return Campaign.threat(level)
        case .endless: return Campaign.threat(Endless.stage(Session.run.depth))
        }
    }

    var upgrades: [Upgrade: Int] {
        switch self {
        case let .campaign(level): return Save.unpack(Save.shared.loadouts[level])
        case .endless: return Save.unpack(Session.run.upgrades)
        }
    }

    var title: String {
        switch self {
        case let .campaign(level): return "РІВЕНЬ \(level)"
        case .endless: return "ПОВЕРХ \(Session.run.depth) · ЖИТТЯ \(Session.run.lives)"
        }
    }

    /// Набір, до якого додасться нове підсилення. У кампанії після боса лишаються тільки
    /// постійні підсилення розділу, тому кожен розділ збираєш заново.
    var base: [Upgrade: Int] {
        if case let .campaign(level) = self, Campaign.isBoss(level) {
            return Save.unpack(Save.shared.loadouts[level - Campaign.chapterSize + 1])
        }
        return upgrades
    }

    var isFinal: Bool {
        if case let .campaign(level) = self { return level == Campaign.count }
        return false
    }

    /// Фіксує проходження рівня з витраченим часом.
    func win(_ time: Double) {
        switch self {
        case let .campaign(level):
            Save.shared.times[level] = min(time, Save.shared.times[level] ?? .infinity)
            if isFinal { Save.shared.finished = true }
        case .endless:
            var run = Session.run
            run.time += time
            Save.shared.run = run
            Save.shared.bestDepth = max(Save.shared.bestDepth, run.depth)
        }
    }

    /// Додає підсилення, відкриває наступний рівень і одразу зберігає.
    func advance(with picked: Upgrade) -> Session {
        var kit = base
        kit[picked, default: 0] += 1
        switch self {
        case let .campaign(level):
            var p = Save.shared
            p.loadouts[level + 1] = Save.pack(kit)
            p.unlocked = max(p.unlocked, level + 1)
            p.current = level + 1
            Save.shared = p
            return .campaign(level + 1)
        case .endless:
            var run = Session.run
            if Endless.isBoss(run.depth) { run.lives += 1 }
            run.depth += 1
            run.upgrades = Save.pack(kit)
            Save.shared.run = run
            return .endless
        }
    }

    /// Смерть. Повертає false, коли забіг закінчено.
    func die() -> Bool {
        guard case .endless = self else { return true }
        var run = Session.run
        run.lives -= 1
        Save.shared.run = run.lives > 0 ? run : nil
        return run.lives > 0
    }

    static func newRun() -> Session {
        Save.shared.run = Save.Run(seed: UInt64.random(in: 1...1_000_000_000))
        return .endless
    }

    /// Три різні підсилення, які ще можна взяти.
    func offer() -> [Upgrade] {
        let kit = base
        return Array(Upgrade.allCases.filter { (kit[$0] ?? 0) < $0.info.limit }.shuffled().prefix(3))
    }
}

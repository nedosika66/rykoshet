import CoreGraphics
import Foundation
import simd

typealias Vec = SIMD2<Double>

extension SIMD2 where Scalar == Double {
    init(_ p: CGPoint) { self.init(Double(p.x), Double(p.y)) }
    init(angle: Double) { self.init(cos(angle), sin(angle)) }
    var cg: CGPoint { CGPoint(x: x, y: y) }
    var angle: Double { atan2(y, x) }
    var len: Double { simd_length(self) }
    var unit: Vec {
        let l = simd_length(self)
        return l > 1e-6 ? self / l : Vec(0, 1)
    }
}

enum EnemyKind {
    case bat, pistol, shotgun, runner, shield, sniper, boss

    static let marks: [Character: EnemyKind] = ["b": .bat, "p": .pistol, "s": .shotgun, "r": .runner, "g": .shield, "k": .sniper, "X": .boss]

    /// Назва картинки; мертвий має ту саму з «_dead».
    var art: String {
        switch self {
        case .bat: return "bat_man"
        case .pistol: return "gun_man"
        case .shotgun: return "shot_man"
        case .runner: return "runner"
        case .shield: return "guard"
        case .sniper: return "sniper"
        case .boss: return "boss"
        }
    }
    var isMelee: Bool { self == .bat || self == .runner || self == .shield }
}

final class Enemy {
    enum Mood { case patrol, search, attack }

    let kind: EnemyKind
    let room: Int
    let radius: Double
    var health: Int
    var pos: Vec
    var prev: Vec
    var vel = Vec.zero
    var facing = Double.random(in: -Double.pi...Double.pi)
    var mood = Mood.patrol
    var stun = 0.0
    var walked = 0.0
    /// Скільки лишилось до пострілу чи удару; nil, коли не цілиться.
    var windup: Double?
    var rest = 0.0
    var alive = true
    var shield = 0.0

    fileprivate var path: [Vec] = []
    fileprivate var pathAge = 0.0
    fileprivate var pause = Double.random(in: 0...1.5)
    fileprivate var target = Vec.zero
    fileprivate var unseen = 0.0
    fileprivate var searchLeft = 0.0
    fileprivate var volleys = 0
    fileprivate var charge = 0.0
    fileprivate var turnIndex = 0

    init(kind: EnemyKind, pos: Vec, room: Int, health: Int = 1) {
        self.kind = kind
        self.pos = pos
        self.prev = pos
        self.room = room
        radius = kind == .boss ? Config.bossRadius : Config.enemyRadius
        self.health = health
    }
}

final class Bullet {
    var pos: Vec
    var prev: Vec
    var vel: Vec
    var hostile: Bool
    var life: Double
    var alive = true
    var bounces = 0
    var pierce = 0
    var explosive = false

    init(pos: Vec, vel: Vec, hostile: Bool, life: Double) {
        self.pos = pos
        self.prev = pos
        self.vel = vel
        self.hostile = hostile
        self.life = life
    }
}

final class Pickup {
    var pos: Vec
    var taken = false
    init(pos: Vec) { self.pos = pos }
}

enum Upgrade: String, CaseIterable {
    case bounce, blast, armor, longer, bolt, magazine, battery, recharge, adrenaline,
         rubber, ricochet, pierce, twin, lastRound, scavenger, magnet, quiet, slow,
         shock, ghost, parry, heavyDoors, splinters, reflex, camouflage, longCombo

    /// Назва, пояснення, значок і скільки разів можна взяти.
    var info: (title: String, note: String, symbol: String, limit: Int) {
        switch self {
        case .bounce: return ("+1 ВІДСКОК", "Ще один удар об стіну за ривок", "arrow.uturn.right", 5)
        case .blast: return ("ВИБУХ", "Убитий ворог вибухає", "burst.fill", 3)
        case .armor: return ("БРОНЯ", "Тримає один удар на поверх", "shield.fill", 3)
        case .longer: return ("ДОВШИЙ РИВОК", "Летиш на третину далі", "wind", 2)
        case .bolt: return ("БЛИСКАВКА", "Б'є ще одного ворога поруч", "bolt.fill", 3)
        case .magazine: return ("+3 ПАТРОНИ", "Більший магазин", "plus.circle.fill", 3)
        case .battery: return ("БАТАРЕЯ", "+1 заряд для ривка", "battery.100", 3)
        case .recharge: return ("ШВИДКА ЗАРЯДКА", "Енергія відновлюється на третину швидше", "bolt.circle.fill", 3)
        case .adrenaline: return ("АДРЕНАЛІН", "Комбо від ×3 заряджає повністю", "heart.fill", 1)
        case .rubber: return ("ГУМОВІ СТІНИ", "Кожен відскок повертає енергію", "arrow.triangle.2.circlepath", 2)
        case .ricochet: return ("РИКОШЕТНІ КУЛІ", "Куля відскакує від стіни", "arrow.triangle.swap", 3)
        case .pierce: return ("ПРОБИВНІ КУЛІ", "Куля летить крізь ворога", "arrow.right.to.line", 3)
        case .twin: return ("ДВІ КУЛІ", "Другий постріл безкоштовно", "equal.circle.fill", 1)
        case .lastRound: return ("ОСТАННЯ КУЛЯ", "Останній патрон вибухає", "flame.fill", 1)
        case .scavenger: return ("МАРОДЕР", "+1 патрон з кожного вбитого", "bag.fill", 3)
        case .magnet: return ("МАГНІТ", "Патрони летять до тебе здалеку", "dot.radiowaves.left.and.right", 2)
        case .quiet: return ("ГЛУШНИК", "Постріли чути не так далеко", "speaker.slash.fill", 2)
        case .slow: return ("ДОВГА МИТЬ", "+1 секунда сповільнення", "clock.fill", 3)
        case .shock: return ("УДАРНА ХВИЛЯ", "Кінець ривка оглушує ворогів поруч", "circle.circle.fill", 2)
        case .ghost: return ("ПРИВИД", "Мить невразливості після ривка", "moon.fill", 2)
        case .parry: return ("ВІДБИВАННЯ", "Ривок повертає кулі ворогам", "arrow.left.arrow.right", 1)
        case .heavyDoors: return ("ВАЖКІ ДВЕРІ", "Двері оглушують далі й довше", "rectangle.portrait.fill", 2)
        case .splinters: return ("ДРУЗКИ", "Вибиті двері та скло вбивають поруч", "sparkles", 1)
        case .reflex: return ("ХОЛОДНА КРОВ", "Вороги довше ціляться", "eye.fill", 2)
        case .camouflage: return ("КАМУФЛЯЖ", "Вороги бачать не так далеко", "eye.slash.fill", 2)
        case .longCombo: return ("ДОВГЕ КОМБО", "Комбо тримається довше", "timer", 2)
        }
    }
}

enum GameEvent {
    case dash
    case tired
    case bounce(Vec, Vec)
    case smash(Thing, Vec)
    case doorOpened(Thing)
    case shot(Vec, Vec, Bool)
    case spark(Vec, Vec)
    case empty
    case alert(Enemy)
    case stunned(Enemy)
    case spawned(Enemy)
    case blocked(Vec, Vec)
    case bossHit(Vec)
    case kill(Enemy, Vec, Int)
    case blast(Vec, Double)
    case bolt(Vec, Vec)
    case pickup(Vec)
    case armorLost
    case died(Vec)
    case cleared
    case exit
}

/// Уся механіка: герой, вороги, кулі, двері. Про SpriteKit нічого не знає.
final class World {
    /// hop: короткий стрибок без енергії, герой у ньому вразливий.
    enum HeroState { case idle, dash, brake, hop, dead }

    var onEvent: (GameEvent) -> Void = { _ in }

    private(set) var map: Map
    private(set) var pos = Vec.zero
    private(set) var prev = Vec.zero
    private(set) var vel = Vec.zero
    private(set) var facing = Double.pi / 2
    private(set) var state = HeroState.idle
    private(set) var safeTime = 0.0
    private(set) var hitStop = 0.0
    private(set) var ammo = Config.magazine
    private(set) var energy = Double(Config.energy)
    private(set) var combo = 0
    private(set) var comboLeft = 0.0
    private(set) var bestCombo = 0
    private(set) var isCleared = false
    private(set) var enemies: [Enemy] = []
    private(set) var bullets: [Bullet] = []
    private(set) var pickups: [Pickup] = []

    private(set) var upgrades: [Upgrade: Int] = [:]
    private var plan: FloorPlan
    private var threat = 0.0
    private var bounced = false
    private var armor = 0
    private var distanceLeft = 0.0
    private var bouncesLeft = 0
    private var gunRest = 0.0
    private var accumulator = 0.0
    private var left = false

    init() {
        plan = handmade[0]
        map = Map(plan)
    }

    var magazine: Int { Config.magazine + level(.magazine) * Config.extraMagazine }
    var maxEnergy: Int { Config.energy + level(.battery) }
    var canDash: Bool { energy >= 1 }
    var slowDuration: Double { Config.slowDuration + Double(level(.slow)) * Config.extraSlow }
    private var exposed: Bool { state == .idle || state == .hop }
    private var pace: Double { 1 + Config.threatPace * threat }
    private var traits: BossTraits { plan.boss ?? Place.club.boss }
    private func level(_ u: Upgrade) -> Int { upgrades[u] ?? 0 }
    private var maxBounces: Int { Config.dashBounces + level(.bounce) }

    // MARK: Поверхи

    /// Починає рівень; `threat` від 0 до 1 пришвидшує ворогів.
    func open(_ plan: FloorPlan, upgrades: [Upgrade: Int], threat: Double) {
        self.plan = plan
        self.upgrades = upgrades
        self.threat = threat
        restart()
    }

    func restart() {
        map = Map(plan)
        pos = map.start
        prev = pos
        vel = .zero
        facing = .pi / 2
        state = .idle
        safeTime = 0
        hitStop = 0
        accumulator = 0
        gunRest = 0
        combo = 0
        comboLeft = 0
        ammo = magazine
        energy = Double(maxEnergy)
        armor = level(.armor)
        isCleared = false
        left = false
        bullets = []
        pickups = []
        enemies = map.spawns.map {
            let kind = EnemyKind.marks[$0.mark] ?? .bat
            return Enemy(kind: kind, pos: $0.pos, room: $0.room, health: kind == .boss ? traits.health : 1)
        }
    }

    // MARK: Керування

    private func reach(_ power: Double) -> Double {
        guard canDash else { return (Config.hopSpeed - Config.hopEndSpeed) / Config.hopDamping }
        let base = Config.dashShort + (Config.dashLong - Config.dashShort) * min(1, max(0, power))
        return base * pow(Config.longerDash, Double(level(.longer)))
    }

    func launch(_ direction: Vec, power: Double) {
        guard state == .idle, !left else { return }
        facing = direction.angle
        guard canDash else {
            vel = direction.unit * Config.hopSpeed
            state = .hop
            onEvent(.tired)
            return
        }
        vel = direction.unit * Config.dashSpeed
        energy -= 1
        state = .dash
        distanceLeft = reach(power)
        bouncesLeft = maxBounces
        bounced = false
        onEvent(.dash)
    }

    func shoot(at point: Vec) {
        guard state != .dead, !left, gunRest <= 0 else { return }
        guard ammo > 0 else { onEvent(.empty); return }
        ammo -= 1
        gunRest = Config.shotGap
        let near = enemies.filter { $0.alive && simd_distance($0.pos, point) < Config.aimAssist }
        let picked = near.min { simd_distance($0.pos, point) < simd_distance($1.pos, point) } ?? target
        let dir = ((picked?.pos ?? point) - pos).unit
        if state == .idle { facing = dir.angle }
        for i in 0...level(.twin) {
            let b = Bullet(pos: pos, vel: Vec(angle: dir.angle + Double(i) * Config.twinSpread) * Config.shotSpeed, hostile: false, life: 2)
            b.bounces = level(.ricochet)
            b.pierce = level(.pierce)
            b.explosive = ammo == 0 && level(.lastRound) > 0
            bullets.append(b)
        }
        onEvent(.shot(pos + dir * 24, dir, false))
        noise(pos, Config.hearShot * pow(Config.quietHearing, Double(level(.quiet))))
    }

    /// Найближчий ворог, якого видно: у нього полетить куля, куди б не тапнули.
    var target: Enemy? {
        enemies.filter { $0.alive && simd_distance($0.pos, pos) < Config.autoAimRange && map.sees(pos, $0.pos) }
            .min { simd_distance($0.pos, pos) < simd_distance($1.pos, pos) }
    }

    /// Прогін тієї самої фізики наперед, тому лінія збігається з ривком.
    func preview(_ direction: Vec, power: Double, _ visit: (Vec, Int) -> Void) {
        var p = pos
        var v = direction.unit * Config.dashSpeed
        var rest = reach(power)
        var bounces = 0
        var walked = 0.0
        let d = Config.dashSpeed * Config.step
        while rest > 0 {
            let hit = travel(&p, &v)
            rest -= d
            walked += d
            if walked >= Config.previewSpacing {
                walked -= Config.previewSpacing
                visit(p, bounces)
            }
            if hit != nil {
                bounces += 1
                if bounces > min(Config.previewBounces, maxBounces) { return }
            }
        }
    }

    // MARK: Час

    /// Повертає частку між двома останніми кроками для плавного малювання.
    func advance(_ dt: Double) -> Double {
        if hitStop > 0 { return min(1, accumulator / Config.step) }
        accumulator += dt
        while accumulator >= Config.step {
            accumulator -= Config.step
            step()
            if hitStop > 0 {
                accumulator = min(accumulator, Config.step)
                break
            }
        }
        return min(1, accumulator / Config.step)
    }

    func tickHitStop(_ realDt: Double) { hitStop = max(0, hitStop - realDt) }

    private func step() {
        let dt = Config.step
        gunRest = max(0, gunRest - dt)
        safeTime = max(0, safeTime - dt)
        if state != .dash && state != .dead {
            gain(dt / Config.energyTime * (1 + Double(level(.recharge)) * Config.rechargeBoost))
        }
        if comboLeft > 0 {
            comboLeft -= dt
            if comboLeft <= 0 { combo = 0 }
        }
        moveHero()
        for e in enemies {
            e.prev = e.pos
            if e.kind == .boss { runBoss(e) } else { runEnemy(e) }
        }
        moveBullets()
        touchEnemies()
        collect()
        enemies.removeAll { !$0.alive }
        bullets.removeAll { !$0.alive }
        pickups.removeAll { $0.taken }
        guard state != .dead else { return }
        if enemies.isEmpty && !isCleared {
            isCleared = true
            bullets = []
            onEvent(.cleared)
        }
        if isCleared, !left, let s = map.stairs {
            let d = simd_abs(pos - s.center) - s.half
            if max(d.x, d.y) < 4 {
                left = true
                onEvent(.exit)
            }
        }
    }

    // MARK: Герой

    private func gain(_ amount: Double) { energy = min(Double(maxEnergy), energy + amount) }

    private func endDash() {
        state = .brake
        if level(.ghost) > 0 { safeTime = max(safeTime, Config.ghostTime * Double(level(.ghost))) }
        guard level(.shock) > 0 else { return }
        let radius = Config.shockRadius * (1 + 0.4 * Double(level(.shock) - 1))
        onEvent(.blast(pos, radius))
        for e in enemies where e.alive && e.kind != .boss && simd_distance(e.pos, pos) < radius && map.sees(pos, e.pos) {
            e.stun = max(e.stun, Config.shockStun)
            e.windup = nil
            e.vel = (e.pos - pos).unit * Config.doorPush
            onEvent(.stunned(e))
        }
    }

    private func travel(_ p: inout Vec, _ v: inout Vec) -> Vec? {
        var hit: Vec?
        p += v * Config.step
        for _ in 0..<3 {
            guard let c = map.contact(p, Config.heroRadius, { !$0.smashable }) else { break }
            p += c.normal * c.depth
            let into = simd_dot(v, c.normal)
            if into < 0 {
                v -= c.normal * (2 * into)
                hit = c.normal
            }
        }
        return hit
    }

    private func moveHero() {
        prev = pos
        guard state != .dead else { return }
        var p = pos, v = vel
        let hit = travel(&p, &v)
        pos = p
        vel = v
        let speed = vel.len
        if speed > 40 {
            while let c = map.contact(pos, Config.heroRadius, { $0.smashable }), let t = c.thing { smash(t, vel.unit) }
        }
        if state == .dash {
            facing = vel.angle
            distanceLeft -= Config.dashSpeed * Config.step
            if let n = hit {
                onEvent(.bounce(pos - n * Config.heroRadius, n))
                bounced = true
                gain(Double(level(.rubber)) * Config.rubberEnergy)
                if bouncesLeft > 0 {
                    bouncesLeft -= 1
                } else {
                    vel *= 0.15
                    distanceLeft = 0
                }
            }
            if distanceLeft <= 0 { endDash() }
        } else {
            if hit != nil { vel *= 0.3 }
            vel *= exp(-(state == .hop ? Config.hopDamping : Config.brakeDamping) * Config.step)
            if state == .hop && vel.len < Config.hopEndSpeed { state = .idle }
            if state == .brake && vel.len < Config.brakeEndSpeed { state = .idle }
        }
    }

    private func smash(_ t: Thing, _ dir: Vec) {
        guard t.state == .whole else { return }
        t.state = .broken
        onEvent(.smash(t, dir))
        noise(t.center, Config.hearCrash)
        if t.prop?.explosive == true {
            explode(t.center, Config.barrelRadius)
            let to = pos - t.center
            if to.len < Config.barrelHurtRadius && map.sees(t.center, pos) { strike(from: to.unit) }
            return
        }
        if level(.splinters) > 0 && (t.isDoor || t.isGlass) {
            for e in enemies where e.alive && simd_distance(e.pos, t.center) < Config.splinterRadius { damage(e, dir, chain: false) }
        }
        guard t.isDoor else { return }
        let heavy = 1 + Double(level(.heavyDoors)) * Config.heavyDoor
        for e in enemies where e.alive && e.kind != .boss {
            let to = e.pos - t.center
            if to.len < Config.doorReach * heavy, simd_dot(to, dir) > -4, map.sees(t.center + dir * 10, e.pos) {
                e.stun = Config.doorStun * heavy
                e.windup = nil
                e.vel = to.unit * Config.doorPush
                onEvent(.stunned(e))
            }
        }
    }

    private func collect() {
        guard state != .dead else { return }
        let pull = Config.pickupMagnet * (1 + Double(level(.magnet)) * Config.magnetBoost)
        for p in pickups where ammo < magazine {
            let to = pos - p.pos
            if to.len < pull && map.sees(p.pos, pos) { p.pos += to.unit * min(to.len, 420 * Config.step) }
            if to.len < 20 {
                p.taken = true
                ammo = min(magazine, ammo + Config.ammoPerKill + level(.scavenger))
                onEvent(.pickup(p.pos))
            }
        }
    }

    private func strike(from dir: Vec) {
        guard exposed, safeTime <= 0, !left, !CommandLine.arguments.contains("-god") else { return }
        if armor > 0 {
            armor -= 1
            safeTime = Config.armorSafeTime
            onEvent(.armorLost)
            return
        }
        state = .dead
        vel = .zero
        combo = 0
        hitStop = Config.hitStop
        onEvent(.died(dir))
    }

    private func touchEnemies() {
        guard state != .dead else { return }
        for e in enemies where e.alive {
            let to = e.pos - pos
            let touch = Config.heroRadius + e.radius
            if exposed {
                if e.kind == .boss && to.len < touch - 2 && e.mood == .attack && e.stun <= 0 { strike(from: -to.unit) }
                continue
            }
            guard to.len < touch + Config.dashReach else { continue }
            let dir = vel.unit
            if blocks(e, dir) && !bounced {
                // Щит спереду відбиває ривок; ззаду або після відскоку він не рятує.
                let n = -to.unit
                let into = simd_dot(vel, n)
                guard into < 0 else { continue }
                vel -= n * (2 * into)
                pos = e.pos + n * (touch + Config.dashReach + 1)
                onEvent(.blocked(e.pos + n * e.radius, n))
                if e.mood != .attack { wake(e) }
            } else if e.kind != .boss {
                damage(e, dir, chain: true)
            } else if simd_dot(vel, to) > 0 {
                damage(e, dir, chain: false)
                let n = -to.unit
                vel -= n * (2 * simd_dot(vel, n))
                onEvent(.bounce(pos - n * Config.heroRadius, n))
            }
        }
    }

    // MARK: Шкода

    private func blocks(_ e: Enemy, _ dir: Vec) -> Bool {
        e.kind == .shield && e.stun <= 0 && simd_dot(Vec(angle: e.facing), -dir) > Config.shieldCover
    }

    private func damage(_ e: Enemy, _ dir: Vec, chain: Bool) {
        guard e.alive, e.shield <= 0 else { return }
        e.health -= 1
        hitStop = Config.hitStop
        if e.health > 0 {
            e.shield = Config.bossShield
            if e.mood != .attack { wake(e) }
            onEvent(.bossHit(e.pos))
            return
        }
        e.alive = false
        combo += 1
        comboLeft = Config.comboTime * (1 + Double(level(.longCombo)) * Config.longCombo)
        gain(Config.energyPerKill)
        if level(.adrenaline) > 0 && combo >= Config.adrenalineCombo { energy = Double(maxEnergy) }
        bestCombo = max(bestCombo, combo)
        pickups.append(Pickup(pos: e.pos))
        onEvent(.kill(e, dir, combo))
        guard chain else { return }
        if level(.blast) > 0 {
            explode(e.pos, Config.blastRadius + Config.blastRadiusPerLevel * Double(level(.blast) - 1))
        }
        if level(.bolt) > 0 {
            let near = enemies.filter { $0.alive && simd_distance($0.pos, e.pos) < Config.boltRange && map.sees(e.pos, $0.pos) }
                .sorted { simd_distance($0.pos, e.pos) < simd_distance($1.pos, e.pos) }
            for o in near.prefix(level(.bolt)) {
                onEvent(.bolt(e.pos, o.pos))
                damage(o, (o.pos - e.pos).unit, chain: false)
            }
        }
    }

    private func explode(_ at: Vec, _ radius: Double) {
        onEvent(.blast(at, radius))
        for o in enemies where o.alive && simd_distance(o.pos, at) < radius + o.radius && map.sees(at, o.pos) {
            damage(o, (o.pos - at).unit, chain: false)
        }
        for t in map.things where t.state == .whole && t.prop?.explosive == true && simd_distance(t.center, at) < radius { smash(t, (t.center - at).unit) }
    }

    private func moveBullets() {
        for b in bullets where b.alive {
            b.prev = b.pos
            b.pos += b.vel * Config.step
            b.life -= Config.step
            let dir = b.vel.unit
            if b.life <= 0 { b.alive = false; continue }
            if let hit = map.hit(b.pos, { $0.stopsBullets }) {
                if let t = hit.thing, t.smashable { smash(t, dir) }
                onEvent(.spark(b.prev, -dir))
                if b.bounces > 0, hit.thing?.smashable != true, let c = map.contact(b.pos, 3, { $0.stopsBullets }) {
                    b.bounces -= 1
                    b.pos = b.prev
                    b.vel -= c.normal * (2 * min(0, simd_dot(b.vel, c.normal)))
                    continue
                }
                b.alive = false
                if b.explosive { explode(b.prev, Config.lastRoundRadius) }
                continue
            }
            if b.hostile {
                if state == .dash && level(.parry) > 0 && simd_distance(b.pos, pos) < Config.heroRadius + 14 {
                    b.hostile = false
                    b.vel = -b.vel.unit * Config.shotSpeed
                    b.life = 2
                    onEvent(.spark(b.pos, -dir))
                } else if exposed && simd_distance(b.pos, pos) < Config.heroRadius + 1 {
                    b.alive = false
                    strike(from: dir)
                }
            } else if let e = enemies.first(where: { $0.alive && simd_distance($0.pos, b.pos) < $0.radius + 4 }) {
                if blocks(e, dir) {
                    b.alive = false
                    onEvent(.blocked(b.pos, -dir))
                    if e.mood != .attack { wake(e) }
                    if b.explosive { explode(b.pos, Config.lastRoundRadius) }
                    continue
                }
                if e.kind != .boss && b.pierce > 0 { b.pierce -= 1 } else { b.alive = false }
                damage(e, dir, chain: true)
                if b.explosive {
                    b.alive = false
                    explode(b.pos, Config.lastRoundRadius)
                }
            }
        }
    }

    // MARK: Вороги

    private func noise(_ at: Vec, _ radius: Double) {
        for e in enemies where e.alive && e.kind != .boss && e.mood != .attack && simd_distance(e.pos, at) < radius {
            if e.mood == .patrol { onEvent(.alert(e)) }
            search(e, at)
        }
    }

    private func search(_ e: Enemy, _ at: Vec) {
        e.mood = .search
        e.windup = nil
        e.target = at
        e.path = map.path(e.pos, at)
        e.searchLeft = Config.searchTime
        e.pause = 0
    }

    private func wake(_ e: Enemy) {
        e.mood = .attack
        e.unseen = 0
        e.pathAge = 1
        e.rest = max(e.rest, 0.12)
        onEvent(.alert(e))
    }

    var sight: Double { Config.sight * pow(Config.camouflage, Double(level(.camouflage))) }

    private func canSee(_ e: Enemy) -> Bool {
        guard state != .dead else { return false }
        let to = pos - e.pos
        let d = to.len
        let base = e.kind == .boss ? Config.sight : e.kind == .sniper ? sight * Config.sniperSight : sight
        let range = e.kind == .boss || e.mood == .attack ? base * 1.35 : base
        guard d < range else { return false }
        let off = abs(remainder(to.angle - e.facing, 2 * .pi))
        let wide = e.mood == .attack ? Config.sightAngle * 1.8 : Config.sightAngle
        guard off < wide || d < Config.senseRadius || e.kind == .boss else { return false }
        return map.sees(e.pos, pos)
    }

    private func turn(_ e: Enemy, to angle: Double, _ rate: Double? = nil) {
        let d = remainder(angle - e.facing, 2 * .pi)
        let limit = (rate ?? (e.kind == .shield ? Config.shieldTurn : Config.turnSpeed)) * Config.step
        e.facing += min(limit, max(-limit, d))
    }

    /// Плавно веде ворога з бажаною швидкістю; стіни й меблі виштовхують його назад.
    private func move(_ e: Enemy, _ want: Vec) {
        var w = want
        let speed = want.len
        if speed > 1 {
            for o in enemies where o !== e && o.alive {
                let away = e.pos - o.pos
                if away.len < e.radius + o.radius + 4 { w += away.unit * speed * 0.7 }
            }
        }
        e.vel += (w - e.vel) * min(1, 9 * Config.step)
        var p = e.pos + e.vel * Config.step
        for _ in 0..<3 {
            guard let c = map.contact(p, e.radius, { _ in true }) else { break }
            if let t = c.thing, t.isDoor, e.stun <= 0 {
                t.state = .open
                onEvent(.doorOpened(t))
                continue
            }
            p += c.normal * c.depth
            let into = simd_dot(e.vel, c.normal)
            if into < 0 { e.vel -= c.normal * into }
            if e.charge > 0 {
                e.charge = 0
                e.stun = Config.bossDaze
                onEvent(.bounce(p - c.normal * e.radius, c.normal))
                onEvent(.stunned(e))
            }
        }
        e.walked += simd_distance(p, e.pos)
        e.pos = p
    }

    /// Іде прокладеним шляхом. Повертає true, коли прийшов.
    private func follow(_ e: Enemy, _ speed: Double) -> Bool {
        while let next = e.path.first, simd_distance(next, e.pos) < 9 { e.path.removeFirst() }
        if e.path.count > 1, map.isClear(e.pos, e.path[1], e.radius - 1) { e.path.removeFirst() }
        guard let next = e.path.first else {
            move(e, .zero)
            return true
        }
        let dir = (next - e.pos).unit
        turn(e, to: dir.angle)
        move(e, dir * speed)
        return false
    }

    private func runEnemy(_ e: Enemy) {
        let dt = Config.step
        if e.stun > 0 {
            e.stun -= dt
            move(e, .zero)
            if e.stun <= 0 { search(e, pos) }
            return
        }
        let seen = canSee(e)
        if seen {
            e.target = pos
            e.unseen = 0
            if e.mood != .attack { wake(e) }
        }
        switch e.mood {
        case .patrol:
            if e.pause > 0 {
                e.pause -= dt
                e.facing += sin(e.pause * 3) * 0.6 * dt
                move(e, .zero)
                if e.pause <= 0 {
                    let cells = map.roomCells[e.room].filter(map.isOpen)
                    if let c = cells.randomElement() { e.path = map.path(e.pos, map.center(c)) }
                }
            } else if follow(e, Config.patrolSpeed) {
                e.pause = Double.random(in: 0.7...2)
            }
        case .search:
            if follow(e, Config.searchSpeed) {
                e.searchLeft -= dt
                e.pause += dt
                e.facing += sin(e.pause * 4) * 2.4 * dt
                if e.pause > 1.3 {
                    e.pause = 0
                    let spot = e.pos + Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 60...150)
                    if map.isOpen(map.index(spot)) { e.path = map.path(e.pos, map.center(map.index(spot))) }
                }
                if e.searchLeft <= 0 {
                    e.mood = .patrol
                    e.pause = 0.5
                }
            }
        case .attack:
            if !seen {
                e.unseen += dt
                if e.unseen > Config.forgetTime && e.windup == nil {
                    search(e, e.target)
                    return
                }
            }
            if e.kind.isMelee { runBat(e, seen) } else { runGunner(e, seen) }
        }
    }

    private func approach(_ e: Enemy, _ speed: Double) {
        e.pathAge += Config.step
        if e.pathAge > 0.3 {
            e.pathAge = 0
            e.path = map.isClear(e.pos, e.target, e.radius - 1) ? [e.target] : map.path(e.pos, e.target)
        }
        _ = follow(e, speed)
    }

    private func runBat(_ e: Enemy, _ seen: Bool) {
        e.rest -= Config.step
        let d = simd_distance(e.pos, pos)
        if let w = e.windup {
            turn(e, to: (e.target - e.pos).angle)
            move(e, .zero)
            e.windup = w - Config.step
            if w <= Config.step {
                e.windup = nil
                e.rest = Config.batRest
                if d < Config.batReach + 8 && map.sees(e.pos, pos) { strike(from: (pos - e.pos).unit) }
            }
        } else if seen && d < Config.batReach && e.rest <= 0 {
            e.windup = e.kind == .runner ? Config.runnerWindup : Config.batWindup
        } else if d > Config.batReach * 0.8 || !seen {
            let speed = e.kind == .runner ? Config.runnerSpeed : e.kind == .shield ? Config.shieldSpeed : Config.rushSpeed
            approach(e, speed * pace)
        } else {
            turn(e, to: (e.target - e.pos).angle)
            move(e, .zero)
        }
    }

    private func runGunner(_ e: Enemy, _ seen: Bool) {
        e.rest -= Config.step
        let shotgun = e.kind == .shotgun, sniper = e.kind == .sniper
        let aim = (e.target - e.pos).angle
        if let w = e.windup {
            turn(e, to: aim, sniper ? 1.6 : 3)
            move(e, .zero)
            e.windup = w - Config.step
            if w <= Config.step {
                e.windup = nil
                e.rest = (shotgun ? Config.shotgunRest : sniper ? Config.sniperRest : Config.pistolRest) / pace
                fire(e, pellets: shotgun ? Config.pellets : 1, life: shotgun ? Config.pelletLife : 2,
                     speed: sniper ? Config.sniperShotSpeed : Config.enemyShotSpeed)
            }
            return
        }
        let d = simd_distance(e.pos, e.target)
        let range = shotgun ? Config.shotgunRange : sniper ? Config.sniperRange : Config.pistolRange
        if seen && d < range * 1.15 {
            turn(e, to: aim)
            move(e, .zero)
            if e.rest <= 0 && abs(remainder(aim - e.facing, 2 * .pi)) < 0.25 { e.windup = (sniper ? Config.sniperWindup : Config.shotWindup) + Double(level(.reflex)) * Config.reflexTime }
        } else {
            approach(e, Config.gunnerSpeed * (shotgun ? 1.35 : 1) * pace)
        }
    }

    private func fire(_ e: Enemy, pellets: Int, life: Double, speed: Double = Config.enemyShotSpeed) {
        let dir = Vec(angle: e.facing)
        for i in 0..<pellets {
            let spread = pellets == 1 ? 0 : (Double(i) / Double(pellets - 1) - 0.5) * 2 * Config.pelletSpread
            let v = Vec(angle: e.facing + spread) * speed
            bullets.append(Bullet(pos: e.pos + dir * e.radius, vel: v, hostile: true, life: life))
        }
        onEvent(.shot(e.pos + dir * (e.radius + 12), dir, true))
    }

    // MARK: Бос

    /// Виконує прийоми по черзі. Після розгону в стіну оглушений і відкритий.
    private func runBoss(_ e: Enemy) {
        let dt = Config.step
        e.shield = max(0, e.shield - dt)
        if e.stun > 0 {
            e.stun -= dt
            move(e, .zero)
            return
        }
        guard e.mood == .attack else {
            if canSee(e) { e.target = pos; wake(e); e.rest = 0.6 } else { move(e, .zero) }
            return
        }
        if state == .dead { move(e, .zero); return }
        e.target = pos
        let aim = (pos - e.pos).angle
        if e.charge > 0 {
            e.charge -= dt
            e.vel = Vec(angle: e.facing) * Config.bossCharge
            move(e, e.vel)
            return
        }
        if let w = e.windup {
            turn(e, to: aim, 3.4)
            move(e, .zero)
            e.windup = w - dt
            guard w <= dt else { return }
            e.windup = nil
            perform(e)
            return
        }
        e.rest -= dt
        if e.rest <= 0 && map.sees(e.pos, pos) {
            turn(e, to: aim)
            move(e, .zero)
            if abs(remainder(aim - e.facing, 2 * .pi)) < 0.2 { e.windup = Config.shotWindup }
        } else {
            approach(e, Config.bossSpeed * traits.speed)
        }
    }

    private func perform(_ e: Enemy) {
        switch traits.moves[e.turnIndex % traits.moves.count] {
        case .volley:
            fire(e, pellets: Config.pellets, life: 2)
            e.volleys += 1
            if e.volleys < Config.bossVolleys {
                e.windup = Config.bossVolleyGap
                return
            }
            e.volleys = 0
        case .charge:
            e.charge = Config.bossChargeTime
        case .ring:
            for i in 0..<Config.bossRingShots {
                let dir = Vec(angle: e.facing + Double(i) / Double(Config.bossRingShots) * 2 * .pi)
                bullets.append(Bullet(pos: e.pos + dir * e.radius, vel: dir * Config.bossRingSpeed, hostile: true, life: 2.5))
            }
            onEvent(.shot(e.pos, Vec(angle: e.facing), true))
        case .summon:
            var left = min(2, Config.bossGuards + 1 - enemies.count)
            for _ in 0..<30 where left > 0 {
                let spot = e.pos + Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 60...130)
                let i = map.index(spot)
                guard map.isOpen(i), simd_distance(map.center(i), pos) > 110, map.sees(e.pos, map.center(i)) else { continue }
                let helper = Enemy(kind: .runner, pos: map.center(i), room: max(0, map.roomOf[i]))
                helper.stun = 0.5
                enemies.append(helper)
                onEvent(.spawned(helper))
                left -= 1
            }
        }
        e.turnIndex += 1
        e.rest = Config.bossRest / pace
    }
}

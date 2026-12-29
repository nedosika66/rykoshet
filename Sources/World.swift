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
    var side: Vec { Vec(-y, x) }
    var unit: Vec {
        let l = simd_length(self)
        return l > 1e-6 ? self / l : Vec(0, 1)
    }
}

enum EnemyKind: CaseIterable {
    case chaser, shooter, shield

    var speed: Double {
        switch self {
        case .chaser: return Config.chaserSpeed
        case .shooter: return Config.shooterSpeed
        case .shield: return Config.shieldSpeed
        }
    }
    var points: Int {
        switch self {
        case .chaser: return Config.chaserPoints
        case .shooter: return Config.shooterPoints
        case .shield: return Config.shieldPoints
        }
    }
}

final class Enemy {
    let kind: EnemyKind
    var pos: Vec
    var prev: Vec
    var vel = Vec.zero
    var facing: Double
    var spawn: Double
    var reload: Double
    var detour = Vec.zero
    var detourTime = 0.0
    var alive = true
    var node: EnemyNode?

    init(kind: EnemyKind, pos: Vec, facing: Double, spawn: Double, reload: Double) {
        self.kind = kind
        self.pos = pos
        self.prev = pos
        self.facing = facing
        self.spawn = spawn
        self.reload = reload
    }
}

final class Bullet {
    var pos: Vec
    var prev: Vec
    let vel: Vec
    var alive = true

    init(pos: Vec, vel: Vec) {
        self.pos = pos
        self.prev = pos
        self.vel = vel
    }
}

struct Block {
    let center: Vec
    let half: Vec
    let style: Int
}

enum Upgrade: CaseIterable {
    case bounce, blast, life, longer, bolt

    var title: String {
        switch self {
        case .bounce: return "+1 відскок"
        case .blast: return "Вибух"
        case .life: return "+1 життя"
        case .longer: return "Довший ривок"
        case .bolt: return "Блискавка"
        }
    }
    var note: String {
        switch self {
        case .bounce: return "Ще один удар об стіну"
        case .blast: return "Убитий ворог вибухає"
        case .life: return "Запас на чорний день"
        case .longer: return "Летиш на третину далі"
        case .bolt: return "Б'є сусіднього ворога"
        }
    }
}

enum GameEvent {
    case trail(Vec, Vec)
    case bounce(Vec, Vec)
    case blocked(Vec)
    case kill(Enemy, Int, Int)
    case blast(Vec, Double)
    case bolt(Vec, Vec)
    case shot(Bullet)
    case bulletGone(Bullet)
    case hurt(Vec)
    case died
    case cleared
}

/// Уся механіка: рух, зіткнення, вороги. Про SpriteKit нічого не знає.
final class World {
    enum HeroState { case idle, dash, brake }

    var lo = Vec.zero
    var hi = Vec(390, 800)
    var onEvent: (GameEvent) -> Void = { _ in }

    private(set) var pos = Vec.zero
    private(set) var prev = Vec.zero
    private(set) var vel = Vec.zero
    private(set) var state = HeroState.idle
    private(set) var safeTime = 0.0
    private(set) var lives = Config.startLives
    private(set) var score = 0
    private(set) var room = 0
    private(set) var hitStop = 0.0
    private(set) var started = false
    private(set) var enemies: [Enemy] = []
    private(set) var bullets: [Bullet] = []
    private(set) var blocks: [Block] = []

    private var combo = 0
    private var distanceLeft = 0.0
    private var bouncesLeft = 0
    private var ricochet = false
    private var maxBounces = Config.dashBounces
    private var dashLength = Config.dashLength
    private var blastLevel = 0
    private var boltLevel = 0
    private var accumulator = 0.0
    private var roomDone = false

    var isOver: Bool { lives <= 0 }

    // MARK: Кімнати

    func reset() {
        lives = Config.startLives
        score = 0
        room = 0
        maxBounces = Config.dashBounces
        dashLength = Config.dashLength
        blastLevel = 0
        boltLevel = 0
        started = false
    }

    func nextRoom() {
        room += 1
        roomDone = false
        combo = 0
        accumulator = 0
        hitStop = 0
        safeTime = 0
        state = .idle
        vel = .zero
        pos = Vec((lo.x + hi.x) / 2, lo.y + (hi.y - lo.y) * 0.2)
        prev = pos
        enemies = []
        bullets = []
        makeBlocks()
        for i in 0..<Config.enemyCount(room: room) { addEnemy(index: i) }
    }

    func apply(_ upgrade: Upgrade) {
        switch upgrade {
        case .bounce: maxBounces += 1
        case .blast: blastLevel += 1
        case .life: lives = min(Config.maxLives, lives + 1)
        case .longer: dashLength *= Config.longerDash
        case .bolt: boltLevel += 1
        }
    }

    func offer() -> [Upgrade] {
        let pool = Upgrade.allCases.filter { $0 != .life || lives < Config.maxLives }
        return Array(pool.shuffled().prefix(3))
    }

    private func makeBlocks() {
        blocks = []
        guard room >= Config.blocksFromRoom else { return }
        let gap = Config.heroRadius * 2 + 22
        let wanted = Int.random(in: 1...Config.maxBlocks)
        for _ in 0..<200 where blocks.count < wanted {
            let style = Int.random(in: 0..<Config.blockSizes.count)
            let size = Config.blockSizes[style]
            let half = Vec(Double(size.width) / 2, Double(size.height) / 2)
            let from = lo + half + Vec(gap, gap)
            let to = hi - half - Vec(gap, gap + 30)
            guard from.x < to.x, from.y < to.y else { continue }
            let c = Vec(Double.random(in: from.x...to.x), Double.random(in: from.y...to.y))
            let toHero = simd_abs(c - pos) - half
            if max(toHero.x, toHero.y) < 60 { continue }
            let clash = blocks.contains { b in
                let d = simd_abs(c - b.center) - half - b.half
                return max(d.x, d.y) < gap
            }
            if !clash { blocks.append(Block(center: c, half: half, style: style)) }
        }
        // Випадкові спроби майже завжди вдалі; центр лишається запасним варіантом.
        if blocks.isEmpty {
            let size = Config.blockSizes[2]
            blocks = [Block(center: (lo + hi) / 2, half: Vec(Double(size.width) / 2, Double(size.height) / 2), style: 2)]
        }
    }

    private func addEnemy(index: Int) {
        var kinds: [EnemyKind] = [.chaser, .chaser]
        if room >= Config.shooterFromRoom { kinds.append(.shooter) }
        if room >= Config.shieldFromRoom { kinds.append(.shield) }
        var kind = kinds.randomElement() ?? .chaser
        // Нові типи гарантовано показуються у своїй першій кімнаті.
        if index == 0 && room == Config.shooterFromRoom { kind = .shooter }
        if index == 0 && room == Config.shieldFromRoom { kind = .shield }

        let m = Config.enemyRadius + 14
        var spot = Vec((lo.x + hi.x) / 2, hi.y - m)
        for attempt in 0..<150 {
            let p = Vec(Double.random(in: lo.x + m...hi.x - m), Double.random(in: lo.y + m...hi.y - m - 34))
            let apart = attempt < 90 ? 48.0 : 30.0
            if simd_distance(p, pos) < Config.spawnDistance { continue }
            if enemies.contains(where: { simd_distance($0.pos, p) < apart }) { continue }
            if blocks.contains(where: { b in
                let d = simd_abs(p - b.center) - b.half
                return max(d.x, d.y) < Config.enemyRadius + 4
            }) { continue }
            spot = p
            break
        }
        enemies.append(Enemy(kind: kind, pos: spot, facing: (pos - spot).angle,
                             spawn: Config.spawnTime + Double(index) * 0.05,
                             reload: Double.random(in: 0.8...1.4) * Config.shootEvery))
    }

    // MARK: Керування

    func launch(_ direction: Vec) {
        guard state == .idle, !roomDone, !isOver else { return }
        vel = direction.unit * Config.dashSpeed
        state = .dash
        distanceLeft = dashLength
        bouncesLeft = maxBounces
        ricochet = false
        combo = 0
        started = true
    }

    /// Прогін тієї самої фізики наперед, тому лінія точно збігається з ривком.
    func preview(_ direction: Vec, _ visit: (Vec, Int) -> Void) {
        var p = pos
        var v = direction.unit * Config.dashSpeed
        var left = dashLength
        var bounces = 0
        var walked = 0.0
        while left > 0 {
            let hit = travel(&p, &v)
            let d = Config.dashSpeed * Config.step
            left -= d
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
            if hitStop > 0 || isOver {
                accumulator = min(accumulator, Config.step)
                break
            }
        }
        return min(1, accumulator / Config.step)
    }

    func tickHitStop(_ realDt: Double) { hitStop = max(0, hitStop - realDt) }

    private func step() {
        moveHero()
        if started {
            moveEnemies()
            moveBullets()
        } else {
            // До першого ривка вороги лише з'являються й чекають.
            for e in enemies where e.spawn > 0 { e.spawn -= Config.step }
        }
        touchEnemies()
        enemies.removeAll { !$0.alive }
        bullets.removeAll { !$0.alive }
        if enemies.isEmpty, !roomDone, !isOver {
            roomDone = true
            for b in bullets { onEvent(.bulletGone(b)) }
            bullets = []
            onEvent(.cleared)
        }
    }

    // MARK: Зіткнення

    private func pushOut(_ p: inout Vec, _ r: Double, _ onHit: (Vec) -> Void) {
        if p.x < lo.x + r { p.x = lo.x + r; onHit(Vec(1, 0)) }
        if p.x > hi.x - r { p.x = hi.x - r; onHit(Vec(-1, 0)) }
        if p.y < lo.y + r { p.y = lo.y + r; onHit(Vec(0, 1)) }
        if p.y > hi.y - r { p.y = hi.y - r; onHit(Vec(0, -1)) }
        for b in blocks {
            let near = simd_clamp(p, b.center - b.half, b.center + b.half)
            let d = p - near
            let l = d.len
            if l >= r { continue }
            let n: Vec
            if l > 1e-6 {
                n = d / l
                p = near + n * r
            } else {
                let off = p - b.center
                let depth = b.half - simd_abs(off)
                if depth.x < depth.y {
                    n = Vec(off.x < 0 ? -1 : 1, 0)
                    p.x = b.center.x + n.x * (b.half.x + r)
                } else {
                    n = Vec(0, off.y < 0 ? -1 : 1)
                    p.y = b.center.y + n.y * (b.half.y + r)
                }
            }
            onHit(n)
        }
    }

    private func travel(_ p: inout Vec, _ v: inout Vec) -> Vec? {
        var out = v
        var hit: Vec?
        p += v * Config.step
        pushOut(&p, Config.heroRadius) { n in
            let into = simd_dot(out, n)
            if into < 0 {
                out -= n * (2 * into)
                hit = n
            }
        }
        v = out
        return hit
    }

    private func moveHero() {
        prev = pos
        safeTime = max(0, safeTime - Config.step)
        var p = pos
        var v = vel
        let hit = travel(&p, &v)
        pos = p
        vel = v
        if state == .dash {
            onEvent(.trail(prev, pos))
            distanceLeft -= Config.dashSpeed * Config.step
            if let n = hit {
                onEvent(.bounce(pos - n * Config.heroRadius, n))
                ricochet = true
                if bouncesLeft > 0 {
                    bouncesLeft -= 1
                } else {
                    vel *= 0.15
                    state = .brake
                }
            }
            if distanceLeft <= 0 { state = .brake }
        } else {
            if hit != nil { vel *= 0.3 }
            vel *= exp(-Config.brakeDamping * Config.step)
            if state == .brake && vel.len < Config.brakeEndSpeed { state = .idle }
        }
    }

    // MARK: Вороги

    private func moveEnemies() {
        let dt = Config.step
        let pace = Config.pace(room: room)
        for e in enemies {
            e.prev = e.pos
            if e.spawn > 0 { e.spawn -= dt; continue }
            let to = pos - e.pos
            let dist = to.len
            let dir = to.unit
            let speed = e.kind.speed * pace
            var want = dir * speed

            switch e.kind {
            case .chaser:
                e.facing = dir.angle
            case .shield:
                let turn = remainder(dir.angle - e.facing, 2 * .pi)
                let limit = Config.shieldTurn * dt
                e.facing += min(limit, max(-limit, turn))
            case .shooter:
                e.facing = dir.angle
                if dist < Config.shooterNear {
                    want = -dir * speed
                } else if dist < Config.shooterFar {
                    want = dir.side * (speed * 0.6)
                }
                e.reload -= dt
                if e.reload <= 0 {
                    e.reload = Config.shootEvery / pace * Double.random(in: 0.85...1.15)
                    let b = Bullet(pos: e.pos + dir * (Config.enemyRadius + 8), vel: dir * Config.bulletSpeed)
                    bullets.append(b)
                    onEvent(.shot(b))
                }
            }

            if e.detourTime > 0 {
                e.detourTime -= dt
                want = e.detour * speed + want * 0.25
            }
            for o in enemies where o !== e {
                let away = e.pos - o.pos
                let gap = away.len
                if gap < Config.enemyRadius * 2 + 8 { want += away.unit * (speed * 0.9) }
            }
            e.vel += (want - e.vel) * min(1, 6 * dt)
            var p = e.pos + e.vel * dt
            pushOut(&p, Config.enemyRadius) { n in
                let into = simd_dot(e.vel, n)
                if into < 0 { e.vel -= n * into }
                // Обхід блока: обраний бік тримаємо, доки не минемо ріг.
                if simd_dot(dir, n) < -0.3 {
                    let t = n.side
                    let guide = e.detourTime > 0 ? e.detour : dir
                    e.detour = simd_dot(t, guide) >= 0 ? t : -t
                    e.detourTime = 0.35
                }
            }
            e.pos = p
        }
    }

    private func moveBullets() {
        let r = Config.bulletRadius
        for b in bullets {
            b.prev = b.pos
            b.pos += b.vel * Config.step
            var p = b.pos
            var gone = false
            pushOut(&p, r) { _ in gone = true }
            if !gone && simd_distance(b.pos, pos) < r + Config.heroRadius - 2 {
                gone = true
                if state == .idle && safeTime <= 0 { hurt(from: b.pos) }
            }
            if gone {
                b.alive = false
                onEvent(.bulletGone(b))
            }
        }
    }

    private func touchEnemies() {
        for e in enemies where e.alive {
            let to = e.pos - pos
            let touch = Config.heroRadius + Config.enemyRadius
            if state == .idle {
                if to.len < touch - 3, safeTime <= 0, e.spawn <= 0, !isOver { hurt(from: e.pos) }
                continue
            }
            if to.len >= touch + Config.dashReach { continue }
            let front = simd_dot(Vec(angle: e.facing), -to.unit) > Config.shieldCover
            if e.kind == .shield && front && !ricochet {
                let n = -to.unit
                let into = simd_dot(vel, n)
                guard into < 0 else { continue }
                vel -= n * (2 * into)
                pos = e.pos + n * (touch + Config.dashReach + 1)
                onEvent(.blocked(e.pos + n * Config.enemyRadius))
                if state == .dash {
                    if bouncesLeft > 0 { bouncesLeft -= 1 } else { state = .brake }
                }
            } else {
                kill(e, direct: true)
            }
        }
    }

    private func kill(_ e: Enemy, direct: Bool) {
        guard e.alive else { return }
        e.alive = false
        combo += 1
        let points = e.kind.points * combo
        score += points
        hitStop = Config.hitStop
        onEvent(.kill(e, combo, points))
        guard direct else { return }
        if blastLevel > 0 {
            let radius = Config.blastRadius + Config.blastRadiusPerLevel * Double(blastLevel - 1)
            onEvent(.blast(e.pos, radius))
            for o in enemies where o.alive && simd_distance(o.pos, e.pos) < radius + Config.enemyRadius {
                kill(o, direct: false)
            }
        }
        if boltLevel > 0 {
            let near = enemies.filter { $0.alive && simd_distance($0.pos, e.pos) < Config.boltRange }
                .sorted { simd_distance($0.pos, e.pos) < simd_distance($1.pos, e.pos) }
            for o in near.prefix(boltLevel) {
                onEvent(.bolt(e.pos, o.pos))
                kill(o, direct: false)
            }
        }
    }

    private func hurt(from source: Vec) {
        guard !isOver else { return }
        lives -= 1
        safeTime = Config.hurtSafeTime
        for e in enemies where simd_distance(e.pos, pos) < Config.hurtPushRadius {
            e.vel = (e.pos - pos).unit * Config.hurtPushSpeed
        }
        onEvent(.hurt(source))
        if isOver { onEvent(.died) }
    }
}

import SpriteKit
import UIKit
import simd

/// Камера, дотики, ефекти та екрани. Механіка живе у World.
final class GameScene: SKScene {
    private enum Phase { case playing, covering, choosing, dead, won }
    private enum BitKind { case shrink, debris, glow, ring }

    private struct Bit {
        let node: SKSpriteNode
        let kind: BitKind
        var life: Double
        let total: Double
        var vel = Vec.zero
        var spin = 0.0
        var size = 1.0
        var strength = 1.0
    }

    var insets = UIEdgeInsets.zero

    private let world = World()
    private let eye = SKCameraNode()
    private let hud = SKNode()
    private let overlay = SKNode()
    private var building = SKNode()
    private var actors = SKNode()
    private var builtFloor = -1
    private var phase = Phase.playing
    private var phaseTime = 0.0
    private var last = 0.0
    private var clock = 0.0
    private var realClock = 0.0
    private var runTime = 0.0
    private var deaths = 0
    private var timeScale = 1.0
    private var slowLeft = Config.slowDuration

    private var hero = PersonNode(nil)
    private var squash = 0.0
    private var people: [ObjectIdentifier: PersonNode] = [:]
    private var things: [ObjectIdentifier: SKNode] = [:]
    private var bulletNodes: [ObjectIdentifier: SKSpriteNode] = [:]
    private var pickupNodes: [ObjectIdentifier: SKSpriteNode] = [:]
    private var danceTiles: [SKSpriteNode] = []
    private var danceBeat = -1
    private var stairs: SKSpriteNode?

    private var bits: [Bit] = []
    private var spare: [SKSpriteNode] = []
    private var decals: [SKSpriteNode] = []
    private var dots: [SKSpriteNode] = []
    private var blobs: [SKSpriteNode] = []
    private var shake = 0.0
    private var tilt = 0.0
    private var look = Vec.zero

    private var touch: UITouch?
    private var dragFrom = Vec.zero
    private var drag = Vec.zero
    private var dragPeak = 0.0
    private var buffered: (dir: Vec, power: Double, time: Double)?
    private var cards: [(frame: CGRect, node: SKNode, upgrade: Upgrade)] = []
    private var pressed: Int?

    private var rounds: [SKSpriteNode] = []
    private let floorLabel = SKLabelNode()
    private let comboLabel = SKLabelNode()
    private let arrow = Look.sprite("chevron", z: 5, tint: Config.cyan)
    private let slowBar = SKSpriteNode(color: Config.cyan, size: CGSize(width: 46, height: 4))
    private let curtain = SKSpriteNode(color: Config.ink, size: .zero)

    private let lightTap = UIImpactFeedbackGenerator(style: .light)
    private let heavyTap = UIImpactFeedbackGenerator(style: .heavy)

    // MARK: Старт

    override func didMove(to view: SKView) {
        guard eye.parent == nil else { return }
        addChild(eye)
        camera = eye
        eye.setScale(Config.zoom)
        for (i, color) in [Config.pink, Config.cyan, UIColor(hex: 0x8A3CFF), Config.gold].enumerated() {
            let b = Look.sprite("soft", z: -60, tint: color, alpha: i == 3 ? 0.35 : 0.6, glow: true)
            blobs.append(b)
            eye.addChild(b)
        }
        hud.zPosition = 100
        overlay.zPosition = 200
        curtain.zPosition = 190
        curtain.isHidden = true
        eye.addChild(hud)
        eye.addChild(overlay)
        eye.addChild(curtain)
        floorLabel.verticalAlignmentMode = .center
        floorLabel.horizontalAlignmentMode = .left
        comboLabel.verticalAlignmentMode = .center
        comboLabel.horizontalAlignmentMode = .right
        arrow.isHidden = true
        slowBar.zPosition = Look.Z.aim
        addChild(slowBar)
        [floorLabel, comboLabel, arrow].forEach(hud.addChild)

        world.onEvent = { [weak self] in self?.handle($0) }
        relayout(size: size, insets: insets, force: true)
        world.newRun()
        openFloor(title: true)
    }

    func relayout(size newSize: CGSize, insets newInsets: UIEdgeInsets, force: Bool = false) {
        guard force || newSize != size || newInsets != insets else { return }
        size = newSize
        insets = newInsets
        guard eye.parent != nil else { return }
        let w = Double(size.width) / 2, h = Double(size.height) / 2
        let top = h - max(14, Double(insets.top)) - 22
        floorLabel.position = CGPoint(x: -w + 20, y: top)
        comboLabel.position = CGPoint(x: w - 20, y: top - 6)
        curtain.size = CGSize(width: w * 2 + 80, height: h * 2 + 80)
        for b in blobs { b.size = CGSize(width: h * 1.7, height: h * 1.7) }
        layoutRounds()
    }

    private func layoutRounds() {
        let w = Double(size.width) / 2, h = Double(size.height) / 2
        while rounds.count < world.magazine {
            let r = Look.sprite("round", z: 1)
            r.setScale(1.25)
            rounds.append(r)
            hud.addChild(r)
        }
        for (i, r) in rounds.enumerated() {
            r.isHidden = i >= world.magazine
            r.position = CGPoint(x: -w + 28 + Double(i) * 16, y: -h + max(14, Double(insets.bottom)) + 18)
        }
    }

    // MARK: Поверхи

    private func openFloor(title: Bool) {
        if builtFloor != world.floor {
            building.removeFromParent()
            (building, danceTiles) = Look.building(world.map)
            addChild(building)
            builtFloor = world.floor
        }
        actors.removeFromParent()
        actors = SKNode()
        addChild(actors)
        bits = []
        spare = []
        decals = []
        dots = []
        people = [:]
        things = [:]
        bulletNodes = [:]
        pickupNodes = [:]

        stairs = nil
        if let s = world.map.stairs {
            let node = Look.sprite("stairs", z: Look.Z.rug, tint: UIColor(hex: 0x5A4E86))
            node.position = s.center.cg
            actors.addChild(node)
            stairs = node
        }
        for t in world.map.things {
            let node = Look.thing(t)
            things[ObjectIdentifier(t)] = node
            actors.addChild(node)
        }
        for e in world.enemies {
            let node = PersonNode(e.kind)
            people[ObjectIdentifier(e)] = node
            actors.addChild(node)
        }
        hero = PersonNode(nil)
        let halo = Look.sprite("soft", z: Look.Z.bodyShade - 0.5, tint: Config.gold, alpha: 0.5, glow: true)
        halo.size = CGSize(width: 100, height: 100)
        hero.addChild(halo)
        actors.addChild(hero)

        buffered = nil
        squash = 0
        shake = 0
        slowLeft = Config.slowDuration
        timeScale = 1
        arrow.isHidden = true
        look = clamped(world.pos)
        layoutRounds()
        refreshHud()
        phase = .playing
        if title { showTitle() }
    }

    private func showTitle() {
        let box = SKNode()
        let small = Look.text("ПОВЕРХ \(world.floor + 1)", 20, .white)
        small.position.y = 38
        let big = Look.text(world.map.plan.name, 44, UIColor(hex: world.map.plan.neon))
        fit(big, Double(size.width) - 40)
        box.addChild(small)
        box.addChild(big)
        if world.floor == Config.firstFloor {
            let how = Look.text("ТЯГНИ: РИВОК    ТАП: ПОСТРІЛ", 14, Config.gold)
            fit(how, Double(size.width) - 40)
            how.position.y = -40
            box.addChild(how)
        }
        box.position.y = Double(size.height) * 0.2
        hud.addChild(box)
        box.setScale(1.5)
        box.alpha = 0
        let come = SKAction.group([.scale(to: 1, duration: 0.18), .fadeIn(withDuration: 0.12)])
        box.run(.sequence([come, .wait(forDuration: world.floor == Config.firstFloor ? 2.4 : 1.3), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    private func fit(_ l: SKLabelNode, _ width: Double) {
        let w = Double(l.frame.width)
        if w > width { l.setScale(width / w) }
    }

    private func cover(_ middle: @escaping () -> Void) {
        phase = .covering
        curtain.isHidden = false
        curtain.alpha = 0
        curtain.run(.sequence([.fadeIn(withDuration: 0.22), .run(middle), .wait(forDuration: 0.12), .fadeOut(withDuration: 0.3), .hide()]))
    }

    private func refreshHud() {
        Look.write(floorLabel, "ПОВЕРХ \(world.floor + 1)", 17, .white)
        for (i, r) in rounds.enumerated() { r.alpha = i < world.ammo ? 1 : 0.22 }
    }

    // MARK: Екрани

    private func showUpgrades() {
        phase = .choosing
        phaseTime = 0
        let w = min(350, Double(size.width) - 44), h = 104.0
        let dim = SKSpriteNode(color: Config.ink.withAlphaComponent(0.72), size: curtain.size)
        overlay.addChild(dim)
        let title = Look.text("ОБЕРИ ПІДСИЛЕННЯ", 25, .white)
        fit(title, w)
        title.position.y = 212
        title.zPosition = 1
        overlay.addChild(title)
        for (i, u) in world.offer().enumerated() {
            let color = [Config.pink, Config.cyan, Config.gold][i]
            let node = SKNode()
            node.position = CGPoint(x: 0, y: 112 - Double(i) * 122)
            node.zPosition = 1
            let plate = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: 18)
            plate.fillColor = Config.ink
            plate.strokeColor = color
            plate.lineWidth = 4
            plate.glowWidth = 3
            let icon = Look.symbol(u.symbol, 34, .white)
            icon.color = color
            icon.colorBlendFactor = 1
            icon.position.x = -w / 2 + 46
            let name = Look.text(u.title, 19, color)
            let note = Look.text(u.note, 12, .white)
            for (l, y) in [(name, 14.0), (note, -16.0)] {
                l.horizontalAlignmentMode = .left
                l.position = CGPoint(x: -w / 2 + 88, y: y)
                fit(l, w - 104)
                l.zPosition = 1
                node.addChild(l)
            }
            icon.zPosition = 1
            node.addChild(plate)
            node.addChild(icon)
            overlay.addChild(node)
            node.setScale(0.01)
            node.run(.sequence([.wait(forDuration: Double(i) * 0.07), .scale(to: 1.06, duration: 0.14), .scale(to: 1, duration: 0.07)]))
            cards.append((CGRect(x: -w / 2, y: Double(node.position.y) - h / 2, width: w, height: h), node, u))
        }
    }

    private func showVictory() {
        phase = .won
        phaseTime = 0
        let old = UserDefaults.standard.double(forKey: "bestTime")
        let record = old == 0 || runTime < old
        if record { UserDefaults.standard.set(runTime, forKey: "bestTime") }
        func clockText(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        overlay.addChild(SKSpriteNode(color: Config.ink.withAlphaComponent(0.72), size: curtain.size))
        let lines: [(String, Double, UIColor, Double)] = [
            ("БУДИНОК", 44, Config.pink, 150), ("ЗАЧИЩЕНО", 44, Config.cyan, 100),
            ("ЧАС \(clockText(runTime))", 28, .white, 30),
            (record ? "НОВИЙ РЕКОРД" : "РЕКОРД \(clockText(old))", 17, Config.gold, -6),
            ("НАЙКРАЩЕ КОМБО ×\(world.bestCombo)", 17, .white, -44), ("СМЕРТЕЙ: \(deaths)", 17, .white, -74),
            ("ТАП: ЩЕ РАЗ", 22, Config.gold, -150)
        ]
        for (text, size, color, y) in lines {
            let l = Look.text(text, size, color)
            fit(l, Double(self.size.width) - 40)
            l.position.y = y
            l.zPosition = 1
            overlay.addChild(l)
        }
    }

    private func clearOverlay() {
        overlay.removeAllChildren()
        cards = []
        pressed = nil
    }

    // MARK: Дотики

    private var power: Double { (drag.len - Config.minDrag) / (Config.fullDrag - Config.minDrag) }
    private var aiming: Bool {
        phase == .playing && touch != nil && world.state == .idle && drag.len >= Config.minDrag
    }

    /// Рух пальця міряємо в координатах екрана, щоб камера на нього не впливала.
    private func screen(_ t: UITouch) -> Vec {
        let p = t.location(in: view)
        return Vec(Double(p.x), -Double(p.y))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touch == nil, let t = touches.first else { return }
        switch phase {
        case .dead:
            if phaseTime > 0.2 { respawn() }
            return
        case .won:
            guard phaseTime > 0.8 else { return }
            cover { [weak self] in
                guard let self else { return }
                self.clearOverlay()
                self.runTime = 0
                self.deaths = 0
                self.world.newRun()
                self.openFloor(title: true)
            }
            return
        default: break
        }
        touch = t
        dragFrom = screen(t)
        drag = .zero
        dragPeak = 0
        if phase == .choosing, phaseTime > 0.35 {
            let p = t.location(in: eye)
            pressed = cards.firstIndex { $0.frame.contains(p) }
            if let pressed { cards[pressed].node.run(.scale(to: 0.94, duration: 0.05)) }
        }
        lightTap.prepare()
        heavyTap.prepare()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        drag = screen(t) - dragFrom
        dragPeak = max(dragPeak, drag.len)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        drag = screen(t) - dragFrom
        dragPeak = max(dragPeak, drag.len)
        if phase == .playing {
            if drag.len >= Config.minDrag {
                if world.state == .idle { launch(drag, power) } else { buffered = (drag, power, Config.inputBuffer) }
            } else if dragPeak < Config.minDrag {
                world.shoot(at: Vec(t.location(in: self)))
            }
        }
        touch = nil
        if phase == .choosing, let i = pressed {
            pressed = nil
            guard cards[i].frame.contains(t.location(in: eye)) else {
                cards[i].node.run(.scale(to: 1, duration: 0.05))
                return
            }
            world.add(cards[i].upgrade)
            cover { [weak self] in
                self?.clearOverlay()
                self?.world.nextFloor()
                self?.openFloor(title: true)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        touch = nil
        if let i = pressed { cards[i].node.run(.scale(to: 1, duration: 0.05)) }
        pressed = nil
    }

    private func launch(_ direction: Vec, _ power: Double) {
        buffered = nil
        slowLeft = Config.slowDuration
        timeScale = 1
        world.launch(direction, power: power)
    }

    private func respawn() {
        world.restartFloor()
        openFloor(title: false)
    }

    // MARK: Події світу

    private func handle(_ event: GameEvent) {
        switch event {
        case .dash:
            addRing(world.pos, 34, .white)
        case let .bounce(p, n):
            lightTap.impactOccurred()
            squash = 1
            shake = max(shake, 3)
            addRing(p, 46, Config.cyan)
            addSparks(p, n, 7, Config.gold)
        case let .smash(t, dir):
            smash(t, dir)
        case let .doorOpened(t):
            open(t)
        case let .shot(p, dir, hostile):
            shake = max(shake, Config.shakeShot)
            if !hostile { lightTap.impactOccurred() }
            addGlow(p, 190, hostile ? Config.pink : Config.gold, 0.10, 0.9)
            addGlow(p + dir * 6, 60, .white, 0.07, 1)
            addSparks(p, dir, 4, Config.gold)
            let side = Vec(dir.y, -dir.x)
            addDebris("shell", p - dir * 18, side * Double.random(in: 70...130) - dir * 30, 1)
            refreshHud()
        case let .spark(p, n):
            addSparks(p, n, 6, Config.gold)
            addGlow(p, 50, Config.gold, 0.08, 0.8)
        case .empty:
            for r in rounds { r.run(.sequence([.moveBy(x: 4, y: 0, duration: 0.04), .moveBy(x: -8, y: 0, duration: 0.06), .moveBy(x: 4, y: 0, duration: 0.04)])) }
        case let .alert(e):
            people[ObjectIdentifier(e)]?.alert()
        case let .stunned(e):
            addRing(e.pos, 30, Config.gold)
        case let .bossHit(p):
            heavyTap.impactOccurred()
            shake = max(shake, Config.shakeCrash)
            bleed(p, world.vel.unit, 8)
            addRing(p, 60, Config.pink)
        case let .kill(e, dir, combo):
            kill(e, dir, combo)
        case let .blast(p, r):
            addRing(p, r, Config.gold)
            addGlow(p, r * 3, Config.gold, 0.2, 0.9)
            addSparks(p, .zero, 14, Config.gold)
        case let .bolt(a, b):
            addBolt(a, b)
        case let .pickup(p):
            addGlow(p, 70, Config.gold, 0.15, 0.8)
            refreshHud()
        case .armorLost:
            heavyTap.impactOccurred()
            shake = Config.shakeDeath
            addRing(world.pos, 90, Config.cyan)
        case let .died(dir):
            heavyTap.impactOccurred()
            shake = Config.shakeDeath
            phase = .dead
            phaseTime = 0
            deaths += 1
            hero.isHidden = true
            bleed(world.pos, dir, 18)
            addDecal("pool", world.pos + dir * 8, tint: Config.blood, z: 0.1)
            addDecal("hero_dead", world.pos + dir * 12, angle: dir.angle + .pi, z: 0.6)
        case .cleared:
            floorCleared()
        case .exit:
            showUpgrades()
        }
    }

    private func kill(_ e: Enemy, _ dir: Vec, _ combo: Int) {
        heavyTap.impactOccurred()
        let boss = e.kind == .boss
        shake = max(shake, Config.shakeKill + Double(min(combo, 6)) + (boss ? 10 : 0))
        people.removeValue(forKey: ObjectIdentifier(e))?.removeFromParent()
        bleed(e.pos, dir, boss ? 26 : 14)
        addDecal("pool", e.pos + dir * 14, tint: Config.blood, scale: boss ? 1.6 : Double.random(in: 0.8...1.1), z: 0.1)
        let art: String
        switch e.kind {
        case .bat: art = "bat_man_dead"
        case .pistol: art = "gun_man_dead"
        case .shotgun: art = "shot_man_dead"
        case .boss: art = "boss_dead"
        }
        addDecal(art, e.pos + dir * 18, angle: dir.angle + .pi + Double.random(in: -0.5...0.5), scale: boss ? 1.55 : 1, z: 0.6)
        if e.kind == .bat { addDebris("bat", e.pos, dir * 160, 1) }
        addGlow(e.pos, 120, Config.pink, 0.12, 0.7)
        if combo > 1 {
            Look.write(comboLabel, "×\(combo)", 46, Config.gold)
            comboLabel.removeAllActions()
            comboLabel.setScale(1.7)
            comboLabel.run(.scale(to: 1, duration: 0.16))
            let l = Look.text("×\(combo)", 26 + Double(min(combo, 8)) * 3, Config.gold)
            l.position = CGPoint(x: e.pos.x, y: e.pos.y + 26)
            l.zPosition = Look.Z.text
            l.setScale(0.3)
            actors.addChild(l)
            l.run(.sequence([.scale(to: 1.25, duration: 0.08), .scale(to: 1, duration: 0.07), .moveBy(x: 0, y: 18, duration: 0.4),
                             .fadeOut(withDuration: 0.12), .removeFromParent()]))
        }
    }

    private func floorCleared() {
        if world.isLastFloor {
            phaseTime = 0
            run(.sequence([.wait(forDuration: 1.3), .run { [weak self] in self?.showVictory() }]))
            return
        }
        guard let stairs, let s = world.map.stairs else { return }
        stairs.color = .white
        let glow = Look.sprite("soft", z: Look.Z.light, tint: Config.cyan, alpha: 0.9, glow: true)
        glow.size = CGSize(width: 260, height: 260)
        glow.position = s.center.cg
        actors.addChild(glow)
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.4, duration: 0.5), .fadeAlpha(to: 0.95, duration: 0.5)])))
        let l = Look.text("СХОДИ ВІДКРИТО", 24, Config.cyan)
        fit(l, Double(size.width) - 60)
        l.position.y = Double(size.height) * 0.22
        hud.addChild(l)
        l.run(.sequence([.wait(forDuration: 1.4), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    private func open(_ t: Thing) {
        guard let node = things[ObjectIdentifier(t)], let body = node.childNode(withName: "body") else { return }
        let half = Config.tile / 2
        let turn = SKAction.rotate(byAngle: .pi / 2 * 0.92, duration: 0.16)
        let slide = SKAction.moveBy(x: t.flat ? -half + 3 : half - 3, y: t.flat ? half : -half + 3, duration: 0.16)
        body.run(.group([turn, slide]))
        node.children.first { $0 !== body }?.isHidden = true
    }

    private func smash(_ t: Thing, _ dir: Vec) {
        things.removeValue(forKey: ObjectIdentifier(t))?.removeFromParent()
        lightTap.impactOccurred()
        shake = max(shake, t.isDoor ? Config.shakeCrash : 4)
        let arts = t.isGlass ? ["shard_glass", "shard_glass2"] : ["shard_wood", "shard_wood2"]
        let along = t.flat ? Vec(1, 0) : Vec(0, 1)
        for i in 0..<(t.isDoor ? 7 : 6) {
            let p = t.center + along * Double.random(in: -18...18)
            let v = dir * Double.random(in: 60...330) + Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 20...110)
            addDebris(arts[i % 2], p, v, Double.random(in: 0.6...1.05))
        }
        addRing(t.center, t.isDoor ? 60 : 36, .white)
        if t.isGlass { addSparks(t.center, dir, 8, Config.cyan) }
        if t.prop?.art == "plant" { addDecal("plant", t.center + dir * 16, angle: Double.random(in: 0...6), scale: 0.8, z: 0.3) }
    }

    // MARK: Кадр

    override func update(_ now: TimeInterval) {
        let dt = last == 0 ? 0 : min(Config.maxFrame, max(0, now - last))
        last = now
        phaseTime += dt
        realClock += dt
        if phase == .playing { runTime += dt }

        if let b = buffered {
            if phase == .playing && world.state == .idle {
                launch(b.dir, b.power)
            } else {
                buffered = b.time > dt ? (b.dir, b.power, b.time - dt) : nil
            }
        }
        let slow = aiming && slowLeft > 0
        slowLeft = aiming ? max(0, slowLeft - dt) : min(Config.slowDuration, slowLeft + dt)
        let target = slow ? Config.slowScale : 1
        timeScale += (target - timeScale) * min(1, dt * 30)
        if abs(timeScale - target) < 0.01 { timeScale = target }

        let frozen = world.hitStop > 0
        let gameDt = frozen ? 0 : dt * timeScale
        clock += gameDt
        var part = 1.0
        if phase == .playing || phase == .dead { part = world.advance(gameDt) }
        if frozen { world.tickHitStop(dt) }
        if phase == .dead && phaseTime > Config.restartDelay { respawn() }

        draw(part, dt, gameDt)
        updateBits(gameDt)
        moveCamera(world.prev + (world.pos - world.prev) * part, dt)
        drawBackdrop()
    }

    private func draw(_ part: Double, _ dt: Double, _ gameDt: Double) {
        let at = world.prev + (world.pos - world.prev) * part
        let rush = min(1, world.vel.len / Config.dashSpeed)
        squash = max(0, squash - dt * 11)
        hero.poseHero(at, facing: aiming ? drag.angle : world.facing, rush: rush, squash: squash, time: clock)
        if world.state != .dead { hero.isHidden = world.safeTime > 0 && Int(clock * 14) % 2 == 0 }
        if rush > 0.5 && gameDt > 0 {
            for (color, off) in [(Config.pink, 7.0), (Config.cyan, -7.0)] {
                let side = Vec(angle: world.facing + .pi / 2) * off
                addTrail(at + side, color)
            }
        }

        let reach = Vec(Double(size.width), Double(size.height)) * (Config.zoom / 2) + Vec(120, 120)
        for e in world.enemies {
            let p = e.prev + (e.pos - e.prev) * part
            let away = simd_abs(p - look)
            people[ObjectIdentifier(e)]?.pose(e, at: p, map: world.map, near: away.x < reach.x && away.y < reach.y, time: clock)
        }
        syncBullets(part)
        syncPickups()
        drawAim()

        slowBar.isHidden = !aiming
        slowBar.position = CGPoint(x: at.x, y: at.y - 34)
        slowBar.xScale = max(0.001, slowLeft / Config.slowDuration)
        comboLabel.isHidden = world.combo < 2
        comboLabel.alpha = min(1, world.comboLeft * 2)
        arrow.isHidden = true
        if phase == .playing, world.isCleared, let s = world.map.stairs { pointArrow(to: s.center, from: at) }

        let beat = Int(realClock * 2.6)
        if beat != danceBeat && !danceTiles.isEmpty {
            danceBeat = beat
            let colors = [Config.pink, Config.cyan, UIColor(hex: 0xA64BFF), Config.gold, UIColor(hex: 0x4D7BFF)]
            for (i, tile) in danceTiles.enumerated() { tile.color = colors[(i * 3 + i / 8 * 2 + beat) % colors.count] }
        }
    }

    private func syncBullets(_ part: Double) {
        var alive = Set<ObjectIdentifier>()
        for b in world.bullets {
            let id = ObjectIdentifier(b)
            alive.insert(id)
            let node: SKSpriteNode
            if let old = bulletNodes[id] {
                node = old
            } else {
                node = take("bullet", b.hostile ? Config.pink : Config.gold, z: Look.Z.bullet)
                node.zRotation = b.vel.angle
                node.size = b.hostile ? CGSize(width: 22, height: 9) : CGSize(width: 30, height: 7)
                bulletNodes[id] = node
            }
            node.position = (b.prev + (b.pos - b.prev) * part).cg
        }
        for (id, node) in bulletNodes where !alive.contains(id) {
            release(node)
            bulletNodes[id] = nil
        }
    }

    private func syncPickups() {
        var alive = Set<ObjectIdentifier>()
        for p in world.pickups {
            let id = ObjectIdentifier(p)
            alive.insert(id)
            let node = pickupNodes[id] ?? take("round", nil, z: Look.Z.pickup)
            pickupNodes[id] = node
            node.position = p.pos.cg
            node.zRotation = 0.5
            node.setScale(1.1 + sin(clock * 6) * 0.15)
        }
        for (id, node) in pickupNodes where !alive.contains(id) {
            release(node)
            pickupNodes[id] = nil
        }
    }

    private func drawAim() {
        var used = 0
        if aiming {
            world.preview(drag, power: power) { p, bounce in
                if used == dots.count {
                    let d = Look.sprite("dot", z: Look.Z.aim, tint: .white)
                    actors.addChild(d)
                    dots.append(d)
                }
                let d = dots[used]
                d.isHidden = false
                d.position = p.cg
                d.color = [UIColor.white, Config.gold, Config.cyan][min(bounce, 2)]
                d.setScale(0.62 - Double(bounce) * 0.1)
                used += 1
            }
        }
        for i in used..<dots.count { dots[i].isHidden = true }
    }

    private func pointArrow(to goal: Vec, from: Vec) {
        let w = Double(size.width) / 2 - 46, h = Double(size.height) / 2 - 130
        let off = (goal - look) / Config.zoom
        let k = min(1, min(w / max(1, abs(off.x)), h / max(1, abs(off.y))))
        arrow.isHidden = k >= 1
        arrow.position = (off * k).cg
        arrow.zRotation = off.angle
        arrow.setScale(1.3 + sin(realClock * 9) * 0.2)
    }

    private func clamped(_ p: Vec) -> Vec {
        let half = Vec(Double(size.width), Double(size.height)) * (Config.zoom / 2)
        let lo = half - Vec(repeating: Config.cameraMargin), hi = world.map.size + Vec(repeating: Config.cameraMargin) - half
        return Vec(lo.x < hi.x ? min(hi.x, max(lo.x, p.x)) : world.map.size.x / 2,
                   lo.y < hi.y ? min(hi.y, max(lo.y, p.y)) : world.map.size.y / 2)
    }

    private func moveCamera(_ p: Vec, _ dt: Double) {
        let lead = aiming ? drag.unit * (Config.cameraLead * min(1, max(0, power))) : .zero
        look += (clamped(p + lead) - look) * (1 - exp(-Config.cameraEase * dt))
        shake = max(0, shake - (shake * 9 + 4) * dt)
        eye.position = CGPoint(x: look.x + Double.random(in: -1...1) * shake, y: look.y + Double.random(in: -1...1) * shake)
        let lean = world.state == .dash ? -world.vel.x / Config.dashSpeed * Config.cameraTilt : 0
        tilt += (lean - tilt) * (1 - exp(-9 * dt))
        eye.zRotation = tilt
    }

    /// Нічне небо поза будинком: повільна зміна відтінку та кольорові плями.
    private func drawBackdrop() {
        let hue = world.map.plan.hue + sin(realClock * 0.12) * 0.12 + 1
        backgroundColor = UIColor(hue: hue.truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.26, alpha: 1)
        let w = Double(size.width) * 0.6, h = Double(size.height) * 0.5
        for (i, b) in blobs.enumerated() {
            let a = realClock * (0.11 + Double(i) * 0.035) + Double(i) * 1.7
            b.position = CGPoint(x: cos(a) * w, y: sin(a * 1.3) * h)
        }
    }

    // MARK: Ефекти

    private func take(_ name: String, _ tint: UIColor?, z: Double, glow: Bool = false) -> SKSpriteNode {
        let node: SKSpriteNode
        if let old = spare.popLast() {
            node = old
        } else {
            node = SKSpriteNode()
            actors.addChild(node)
        }
        node.setScale(1)
        node.texture = Look.texture(name)
        node.size = Look.size(name)
        node.color = tint ?? .white
        node.colorBlendFactor = tint == nil ? 0 : 1
        node.blendMode = glow ? .add : .alpha
        node.alpha = 1
        node.zRotation = 0
        node.zPosition = z
        node.isHidden = false
        return node
    }

    private func release(_ node: SKSpriteNode) {
        node.isHidden = true
        spare.append(node)
    }

    /// Сліди на підлозі живуть до межі, далі зникають найстаріші.
    private func keep(_ node: SKSpriteNode) {
        decals.append(node)
        if decals.count > Config.maxDecals { release(decals.removeFirst()) }
    }

    private func addDecal(_ name: String, _ p: Vec, tint: UIColor? = nil, angle: Double? = nil, scale: Double = 1, z: Double = 0) {
        let node = take(name, tint, z: Look.Z.decal + z)
        node.position = p.cg
        node.zRotation = angle ?? Double.random(in: 0...6)
        node.setScale(scale)
        keep(node)
    }

    private func bleed(_ p: Vec, _ dir: Vec, _ drops: Int) {
        for i in 0..<2 {
            addDecal("blood_\(Int.random(in: 0...3))", p + dir * (12 + Double(i) * 26), tint: Config.blood, scale: Double.random(in: 0.7...1.2))
        }
        for i in 0..<drops {
            let node = take("dot", Config.blood, z: Look.Z.fx)
            node.position = p.cg
            let v = dir * Double.random(in: 60...380) + Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 20...150)
            // Кілька крапель лишаються назавжди, решта висихає на льоту.
            let kind: BitKind = i % 4 == 0 ? .debris : .shrink
            let size = Double.random(in: 0.25...0.7)
            node.setScale(size)
            bits.append(Bit(node: node, kind: kind, life: 0.5, total: 0.5, vel: v, size: size))
        }
    }

    private func addDebris(_ name: String, _ p: Vec, _ v: Vec, _ size: Double) {
        let node = take(name, nil, z: Look.Z.decal + 0.4)
        node.position = p.cg
        node.zRotation = Double.random(in: 0...6)
        node.setScale(size)
        bits.append(Bit(node: node, kind: .debris, life: 0.6, total: 0.6, vel: v, spin: Double.random(in: -14...14), size: size))
    }

    private func addTrail(_ p: Vec, _ color: UIColor) {
        let node = take("soft", color, z: Look.Z.bodyShade + 0.5, glow: true)
        node.position = p.cg
        let size = 0.62
        node.setScale(size)
        bits.append(Bit(node: node, kind: .shrink, life: 0.26, total: 0.26, size: size))
    }

    private func addSparks(_ p: Vec, _ dir: Vec, _ count: Int, _ color: UIColor) {
        for _ in 0..<count {
            let node = take("bullet", color, z: Look.Z.fx, glow: true)
            node.position = p.cg
            let v = dir * Double.random(in: 60...240) + Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 40...170)
            node.zRotation = v.angle
            let life = Double.random(in: 0.12...0.3), size = Double.random(in: 0.4...0.9)
            bits.append(Bit(node: node, kind: .shrink, life: life, total: life, vel: v, size: size))
        }
    }

    private func addGlow(_ p: Vec, _ width: Double, _ color: UIColor, _ life: Double, _ strength: Double) {
        let node = take("soft", color, z: Look.Z.fx, glow: true)
        node.position = p.cg
        node.size = CGSize(width: width, height: width)
        node.alpha = strength
        bits.append(Bit(node: node, kind: .glow, life: life, total: life, strength: strength))
    }

    private func addRing(_ p: Vec, _ radius: Double, _ color: UIColor) {
        let node = take("ring", color, z: Look.Z.fx, glow: true)
        node.position = p.cg
        node.setScale(0.05)
        bits.append(Bit(node: node, kind: .ring, life: 0.3, total: 0.3, size: radius / 32))
    }

    private func addBolt(_ a: Vec, _ b: Vec) {
        let path = CGMutablePath()
        path.move(to: a.cg)
        let side = Vec(angle: (b - a).angle + .pi / 2)
        for i in 1..<7 {
            let off = (i % 2 == 0 ? 1.0 : -1.0) * Double.random(in: 5...13)
            path.addLine(to: (a + (b - a) * (Double(i) / 7) + side * off).cg)
        }
        path.addLine(to: b.cg)
        let node = SKShapeNode(path: path)
        node.strokeColor = Config.cyan
        node.lineWidth = 4
        node.glowWidth = 5
        node.blendMode = .add
        node.zPosition = Look.Z.fx
        actors.addChild(node)
        node.run(.sequence([.wait(forDuration: 0.16), .fadeOut(withDuration: 0.08), .removeFromParent()]))
    }

    private func updateBits(_ dt: Double) {
        guard dt > 0 else { return }
        var i = 0
        while i < bits.count {
            bits[i].life -= dt
            let bit = bits[i]
            if bit.life <= 0 {
                if bit.kind == .debris {
                    bit.node.zPosition = Look.Z.decal + 0.4
                    keep(bit.node)
                } else {
                    release(bit.node)
                }
                bits.swapAt(i, bits.count - 1)
                bits.removeLast()
                continue
            }
            let left = bit.life / bit.total
            switch bit.kind {
            case .shrink: bit.node.setScale(max(0.01, bit.size * left))
            case .glow: bit.node.alpha = bit.strength * left
            case .ring:
                bit.node.setScale(max(0.05, bit.size * (1 - left * left)))
                bit.node.alpha = left
            case .debris: bit.node.zRotation += bit.spin * dt * left
            }
            if bit.vel != .zero {
                // Уламки не пролітають крізь стіни.
                let next = Vec(bit.node.position) + bit.vel * dt
                if world.map.isWall(world.map.index(next)) {
                    bits[i].vel *= -0.3
                } else {
                    bit.node.position = next.cg
                    bits[i].vel *= max(0, 1 - 5 * dt)
                }
            }
            i += 1
        }
    }
}

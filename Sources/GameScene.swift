import SpriteKit
import UIKit
import simd

/// Камера, дотики, ефекти та екрани. Механіка живе у World.
final class GameScene: SKScene {
    private enum Phase { case menu, playing, paused, covering, choosing, dead, won }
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
    private var panel: Panel?
    private var building = SKNode()
    private var actors = SKNode()
    private var session = Session.campaign(1)
    private var lastDepth = 0
    private var runGoesOn = true
    private let rain = SKEmitterNode()
    private var phase = Phase.playing
    private var phaseTime = 0.0
    private var last = 0.0
    private var clock = 0.0
    private var realClock = 0.0
    private var levelTime = 0.0
    private var timeScale = 1.0
    private var slowLeft = Config.slowDuration
    private var pan = 0.0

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
    private var shooters = Set<UITouch>()

    private var rounds: [SKSpriteNode] = []
    private let floorLabel = Caption()
    private let comboLabel = Caption()
    private let arrow = Look.sprite("chevron", z: 5, tint: Config.cyan)
    private let slowBar = SKSpriteNode(color: Config.cyan, size: CGSize(width: 46, height: 4))
    private let marker = Look.sprite("ring", z: Look.Z.aim, tint: Config.pink, glow: true)
    private var charges: [(back: SKSpriteNode, fill: SKSpriteNode)] = []
    private let pauseButton = SKNode()
    private let curtain = SKSpriteNode(color: Config.ink, size: .zero)

    private let lightTap = UIImpactFeedbackGenerator(style: .light)
    private let heavyTap = UIImpactFeedbackGenerator(style: .heavy)

    // MARK: Старт

    override func didMove(to view: SKView) {
        guard eye.parent == nil else { return }
        Look.warmUp()
        addChild(eye)
        camera = eye
        eye.setScale(Config.zoom)
        for (i, color) in [Config.pink, Config.cyan, UIColor(hex: 0x8A3CFF), Config.gold].enumerated() {
            let b = Look.sprite("soft", z: -60, tint: color, alpha: i == 3 ? 0.35 : 0.6, glow: true)
            blobs.append(b)
            eye.addChild(b)
        }
        hud.zPosition = 100
        curtain.zPosition = 190
        curtain.isHidden = true
        eye.addChild(hud)
        eye.addChild(curtain)
        floorLabel.horizontalAlignmentMode = .left
        comboLabel.horizontalAlignmentMode = .right
        arrow.isHidden = true
        slowBar.zPosition = Look.Z.aim
        addChild(slowBar)
        marker.isHidden = true
        addChild(marker)
        rain.particleTexture = Look.texture("bullet")
        rain.particleSize = CGSize(width: 26, height: 1.6)
        rain.particleColor = Config.cyan
        rain.particleColorBlendFactor = 1
        rain.particleAlpha = 0.35
        rain.particleBirthRate = 130
        rain.particleLifetime = 0.55
        rain.particleSpeed = 900
        rain.emissionAngle = -1.9
        rain.particleRotation = -1.9
        rain.particlePositionRange = CGVector(dx: 900, dy: 700)
        rain.zPosition = 60
        rain.isHidden = true
        eye.addChild(rain)
        for x in [-6.0, 6.0] {
            let bar = SKSpriteNode(color: .white, size: CGSize(width: 6, height: 22))
            let shade = SKSpriteNode(color: Config.ink, size: bar.size)
            shade.position = CGPoint(x: 2, y: -2)
            shade.zPosition = -0.5
            bar.position.x = x
            bar.addChild(shade)
            pauseButton.addChild(bar)
        }
        [floorLabel, comboLabel, arrow, pauseButton].forEach(hud.addChild)
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pause()
        }

        world.onEvent = { [weak self] in self?.handle($0) }
        relayout(size: size, insets: insets, force: true)
        openMenu()
    }

    func relayout(size newSize: CGSize, insets newInsets: UIEdgeInsets, force: Bool = false) {
        guard force || newSize != size || newInsets != insets else { return }
        size = newSize
        insets = newInsets
        guard eye.parent != nil else { return }
        let w = Double(size.width) / 2, h = Double(size.height) / 2
        let top = h - max(14, Double(insets.top)) - 22
        floorLabel.position = CGPoint(x: -w + 20, y: top)
        pauseButton.position = CGPoint(x: w - 32, y: top)
        comboLabel.position = CGPoint(x: w - 20, y: top - 50)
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

    // MARK: Екрани

    private func show(_ next: Panel?) {
        panel?.removeFromParent()
        panel = next
        guard let next else { return }
        next.zPosition = 150
        eye.addChild(next)
    }

    private func openMenu() {
        session = .campaign(min(Save.shared.current, Campaign.count))
        openLevel(title: false, menu: true)
        phase = .menu
        hud.isHidden = true
        showMenu()
    }

    private func showMenu() {
        show(Panel.menu(size, play: { [weak self] in
            self?.start(.campaign(min(Save.shared.current, Campaign.count)))
        }, levels: { [weak self] in
            self?.showLevels((min(Save.shared.current, Campaign.count) - 1) / Campaign.chapterSize)
        }, endless: { [weak self] in
            if let run = Save.shared.run { self?.showEndless(run) } else { self?.start(Session.newRun()) }
        }, settings: { [weak self] in
            self?.showSettings(false) { self?.showMenu() }
        }))
    }

    private func showLevels(_ page: Int) {
        show(Panel.levels(size, page: page, turn: { [weak self] in self?.showLevels($0) }, pick: { [weak self] level in
            Save.shared.current = level
            self?.start(.campaign(level))
        }, back: { [weak self] in self?.showMenu() }))
    }

    private func showEndless(_ run: Save.Run) {
        show(Panel.endless(size, run: run, resume: { [weak self] in self?.start(.endless) },
                           fresh: { [weak self] in self?.start(Session.newRun()) }, back: { [weak self] in self?.showMenu() }))
    }

    private func showSettings(_ asking: Bool, back: @escaping () -> Void) {
        show(Panel.settings(size, asking: asking, reload: { [weak self] in self?.showSettings($0, back: back) }, back: back))
    }

    private func start(_ next: Session) {
        cover { [weak self] in
            self?.show(nil)
            self?.session = next
            self?.openLevel(title: true)
        }
    }

    private func pause() {
        guard phase == .playing, !(world.map.stairs == nil && world.isCleared) else { return }
        phase = .paused
        touch = nil
        shooters = []
        buffered = nil
        Sound.shared.duck(true)
        showPause()
    }

    private func showPause() {
        // У нескінченному режимі рестарт був би безкоштовним життям.
        var restart: (() -> Void)?
        if case .campaign = session {
            restart = { [weak self] in
                self?.show(nil)
                Sound.shared.duck(false)
                self?.respawn()
            }
        }
        show(Panel.pause(size, resume: { [weak self] in
            self?.show(nil)
            self?.phase = .playing
            Sound.shared.duck(false)
        }, restart: restart, settings: { [weak self] in
            self?.showSettings(false) { self?.showPause() }
        }, quit: { [weak self] in
            Sound.shared.duck(false)
            self?.quit()
        }))
    }

    private func finishLevel() {
        guard phase == .playing else { return }
        touch = nil
        session.win(levelTime)
        if session.isFinal {
            phase = .won
            show(Panel.result(size, ["МІСТО", "ЗАЧИЩЕНО"], ["УСІ \(Campaign.count) РІВНІВ ПРОЙДЕНО", "КОМБО ×\(Settings.bestCombo)"],
                              again: nil, menu: { [weak self] in self?.quit() }))
            return
        }
        phase = .choosing
        var note: String?
        if case .campaign = session, session.isBoss { note = "ЦЕ ЗАЛИШИТЬСЯ НАЗАВЖДИ, РЕШТА РОЗДІЛУ ЗГОРИТЬ" }
        if case .endless = session, session.isBoss { note = "І +1 ЖИТТЯ" }
        show(Panel.upgrades(size, session.offer(), note: note) { [weak self] u in
            guard let self else { return }
            Sound.shared.play(.upgrade)
            // Зберігаємо одразу: вихід із гри на цьому місці нічого не губить.
            self.start(self.session.advance(with: u))
        })
    }

    private func showRunOver() {
        phase = .won
        touch = nil
        show(Panel.result(size, ["ЗАБІГ", "ЗАКІНЧЕНО"], ["ДІЙШОВ ДО ПОВЕРХУ \(lastDepth)", "РЕКОРД: \(Save.shared.bestDepth)", "КОМБО ×\(world.bestCombo)"],
                          again: ("НОВИЙ ЗАБІГ", { [weak self] in self?.start(Session.newRun()) }), menu: { [weak self] in self?.quit() }))
    }

    private func quit() {
        cover(then: .menu) { [weak self] in self?.openMenu() }
    }

    // MARK: Поверхи

    /// Завантажує рівень поточної сесії та будує для нього сцену.
    private func openLevel(title: Bool, menu: Bool = false) {
        world.open(session.plan, upgrades: session.upgrades, threat: session.threat)
        building.removeFromParent()
        (building, danceTiles) = Look.building(world.map)
        addChild(building)
        rain.isHidden = !world.map.plan.rain
        levelTime = 0
        Sound.shared.music(menu ? "menu" : session.place.music)
        setStage(title: title)
    }

    /// Розставляє все рухоме; після смерті викликається без перебудови стін.
    private func setStage(title: Bool) {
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
            let node = Look.sprite(world.map.plan.outdoor ? "exit" : "stairs", z: Look.Z.rug, tint: UIColor(hex: 0x5A4E86))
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
            addPerson(e)
        }
        hero = PersonNode(nil)
        let halo = Look.sprite("soft", z: Look.Z.bodyShade - 0.5, tint: Config.gold, alpha: 0.5, glow: true)
        halo.size = CGSize(width: 100, height: 100)
        hero.addChild(halo)
        actors.addChild(hero)

        buffered = nil
        squash = 0
        shake = 0
        slowLeft = world.slowDuration
        timeScale = 1
        hud.isHidden = false
        shooters = []
        arrow.isHidden = true
        look = clamped(world.pos)
        layoutRounds()
        layoutCharges()
        refreshHud()
        phase = .playing
        if title { showTitle() }
    }

    private func addPerson(_ e: Enemy) {
        let node = PersonNode(e.kind, health: e.health)
        people[ObjectIdentifier(e)] = node
        actors.addChild(node)
    }

    private func layoutCharges() {
        while charges.count < world.maxEnergy {
            let back = SKSpriteNode(color: Config.ink, size: CGSize(width: 14, height: 7))
            let fill = SKSpriteNode(color: Config.cyan, size: CGSize(width: 11, height: 4))
            back.zPosition = Look.Z.aim
            fill.zPosition = Look.Z.aim + 0.5
            fill.anchorPoint = CGPoint(x: 0, y: 0.5)
            addChild(back)
            addChild(fill)
            charges.append((back, fill))
        }
    }

    private func showTitle() {
        let box = SKNode()
        let small = Look.text(session.title, 20, .white)
        small.position.y = 38
        let big = Look.text(world.map.plan.name, 44, UIColor(hex: world.map.plan.neon))
        fit(big, Double(size.width) - 40)
        box.addChild(small)
        box.addChild(big)
        if session.isBoss {
            let who = Look.text("БОС: \(session.place.boss.name)", 22, Config.gold)
            fit(who, Double(size.width) - 40)
            who.position.y = -42
            box.addChild(who)
        }
        let lesson = world.upgrades.isEmpty && !session.isBoss
        if lesson {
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
        box.run(.sequence([come, .wait(forDuration: lesson ? 2.4 : 1.4), .fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    private func fit(_ l: SKLabelNode, _ width: Double) {
        let w = Double(l.frame.width)
        if w > width { l.setScale(width / w) }
    }

    /// Затемнення, під яким міняється сцена. Під час нього гра стоїть.
    private func cover(then next: Phase = .playing, _ middle: @escaping () -> Void) {
        phase = .covering
        curtain.isHidden = false
        curtain.alpha = 0
        curtain.run(.sequence([.fadeIn(withDuration: 0.22), .run { [weak self] in
            middle()
            self?.phase = next
        }, .wait(forDuration: 0.12), .fadeOut(withDuration: 0.3), .hide()]))
    }

    private func refreshHud() {
        floorLabel.write(session.title, 17, .white)
        for (i, r) in rounds.enumerated() { r.alpha = i < world.ammo ? 1 : 0.22 }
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
        guard phase != .covering else { return }
        for t in touches {
            if let panel {
                guard touch == nil else { continue }
                touch = t
                panel.press(t.location(in: eye), delay: phase == .choosing ? 0.4 : 0.15)
            } else if phase == .dead {
                if phaseTime > 0.2 { revive() }
            } else if phase == .playing {
                let p = t.location(in: hud)
                if hypot(p.x - pauseButton.position.x, p.y - pauseButton.position.y) < 32 {
                    pause()
                    return
                }
                if touch == nil {
                    touch = t
                    dragFrom = screen(t)
                    drag = .zero
                    dragPeak = 0
                } else {
                    // Другий палець стріляє, поки перший цілиться для ривка.
                    shooters.insert(t)
                }
                lightTap.prepare()
                heavyTap.prepare()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        drag = screen(t) - dragFrom
        dragPeak = max(dragPeak, drag.len)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches where shooters.remove(t) != nil {
            if phase == .playing { world.shoot(at: Vec(t.location(in: self))) }
        }
        guard let t = touch, touches.contains(t) else { return }
        touch = nil
        if let panel {
            panel.release(t.location(in: eye))
            return
        }
        guard phase == .playing else { return }
        drag = screen(t) - dragFrom
        dragPeak = max(dragPeak, drag.len)
        if drag.len >= Config.minDrag {
            if world.state == .idle { launch(drag, power) } else { buffered = (drag, power, Config.inputBuffer) }
        } else if dragPeak < Config.minDrag {
            world.shoot(at: Vec(t.location(in: self)))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        shooters.subtract(touches)
        guard let t = touch, touches.contains(t) else { return }
        touch = nil
        panel?.release(nil)
    }

    private func launch(_ direction: Vec, _ power: Double) {
        buffered = nil
        slowLeft = world.slowDuration
        timeScale = 1
        world.launch(direction, power: power)
    }

    private func revive() {
        if runGoesOn { respawn() } else { showRunOver() }
    }

    private func respawn() {
        world.restart()
        setStage(title: false)
    }

    private func buzz(_ tap: UIImpactFeedbackGenerator) {
        if Settings.vibration { tap.impactOccurred() }
    }

    // MARK: Події світу

    private func handle(_ event: GameEvent) {
        switch event {
        case .dash:
            Sound.shared.play(.dash)
            addRing(world.pos, 34, .white)
        case .tired:
            Sound.shared.play(.noEnergy)
            for c in charges {
                c.back.color = Config.pink
                c.back.run(.sequence([.wait(forDuration: 0.25), .colorize(with: Config.ink, colorBlendFactor: 1, duration: 0.15)]))
            }
        case let .bounce(p, n):
            Sound.shared.play(.bounce)
            buzz(lightTap)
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
            if !hostile { buzz(lightTap) }
            Sound.shared.play(hostile ? .shotEnemy : .shot)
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
            Sound.shared.play(.empty)
            for r in rounds { r.run(.sequence([.moveBy(x: 4, y: 0, duration: 0.04), .moveBy(x: -8, y: 0, duration: 0.06), .moveBy(x: 4, y: 0, duration: 0.04)])) }
        case let .alert(e):
            people[ObjectIdentifier(e)]?.alert()
            if e.kind == .boss { Sound.shared.music("boss") }
        case let .stunned(e):
            addRing(e.pos, 30, Config.gold)
        case let .spawned(e):
            addPerson(e)
            addRing(e.pos, 40, Config.pink)
        case let .blocked(p, n):
            Sound.shared.play(.bounce)
            buzz(lightTap)
            shake = max(shake, 3)
            addSparks(p, n, 8, Config.cyan)
        case let .bossHit(p):
            Sound.shared.play(.bossHit)
            buzz(heavyTap)
            shake = max(shake, Config.shakeCrash)
            bleed(p, world.vel.unit, 8)
            addRing(p, 60, Config.pink)
        case let .kill(e, dir, combo):
            kill(e, dir, combo)
        case let .blast(p, r):
            Sound.shared.play(.shotgun)
            addRing(p, r, Config.gold)
            addGlow(p, r * 3, Config.gold, 0.2, 0.9)
            addSparks(p, .zero, 14, Config.gold)
        case let .bolt(a, b):
            addBolt(a, b)
        case let .pickup(p):
            Sound.shared.play(.pickup)
            addGlow(p, 70, Config.gold, 0.15, 0.8)
            refreshHud()
        case .armorLost:
            Sound.shared.play(.glass)
            buzz(heavyTap)
            shake = Config.shakeDeath
            addRing(world.pos, 90, Config.cyan)
        case let .died(dir):
            buzz(heavyTap)
            shake = Config.shakeDeath
            phase = .dead
            phaseTime = 0
            lastDepth = Save.shared.run?.depth ?? 0
            runGoesOn = session.die()
            Sound.shared.play(.death)
            hero.isHidden = true
            bleed(world.pos, dir, 18)
            addDecal("pool", world.pos + dir * 8, tint: Config.blood, z: 0.1)
            addDecal("hero_dead", world.pos + dir * 12, angle: dir.angle + .pi, scale: 1.12, z: 0.6)
        case .cleared:
            floorCleared()
        case .exit:
            finishLevel()
        }
    }

    private func kill(_ e: Enemy, _ dir: Vec, _ combo: Int) {
        buzz(heavyTap)
        Sound.shared.play(.kill)
        if combo > Settings.bestCombo { Settings.bestCombo = combo }
        let boss = e.kind == .boss
        shake = max(shake, Config.shakeKill + Double(min(combo, 6)) + (boss ? 10 : 0))
        people.removeValue(forKey: ObjectIdentifier(e))?.removeFromParent()
        bleed(e.pos, dir, boss ? 26 : 14)
        addDecal("pool", e.pos + dir * 14, tint: Config.blood, scale: boss ? 1.6 : Double.random(in: 0.8...1.1), z: 0.1)
        addDecal(e.kind.art + "_dead", e.pos + dir * 18, angle: dir.angle + .pi + Double.random(in: -0.5...0.5), scale: boss ? 1.6 : 1.12, z: 0.6)
        if e.kind == .bat { addDebris("bat", e.pos, dir * 160, 1) }
        addGlow(e.pos, 120, Config.pink, 0.12, 0.7)
        if combo > 1 {
            comboLabel.write("×\(combo)", 46, Config.gold)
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
        Sound.shared.play(.clear)
        guard let stairs, let s = world.map.stairs else {
            // Після боса виходу шукати не треба.
            run(.sequence([.wait(forDuration: 1.3), .run { [weak self] in self?.finishLevel() }]))
            return
        }
        stairs.color = .white
        let glow = Look.sprite("soft", z: Look.Z.light, tint: Config.cyan, alpha: 0.9, glow: true)
        glow.size = CGSize(width: 260, height: 260)
        glow.position = s.center.cg
        actors.addChild(glow)
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.4, duration: 0.5), .fadeAlpha(to: 0.95, duration: 0.5)])))
        let l = Look.text(world.map.plan.outdoor ? "ВИХІД ВІДКРИТО" : "СХОДИ ВІДКРИТО", 24, Config.cyan)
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
        buzz(lightTap)
        Sound.shared.play(t.isGlass ? .glass : .door, t.isDoor || t.isGlass ? 1 : 0.6)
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
        if t.prop?.explosive == true {
            addGlow(t.center, 360, Config.gold, 0.25, 1)
            shake = max(shake, 12)
        }
        if t.prop?.art == "plant" { addDecal("plant", t.center + dir * 16, angle: Double.random(in: 0...6), scale: 0.8, z: 0.3) }
    }

    // MARK: Кадр

    override func update(_ now: TimeInterval) {
        let dt = last == 0 ? 0 : min(Config.maxFrame, max(0, now - last))
        if last > 0, now - last > 0.2 || Int(now) % 5 == 0 && Int(now) != Int(now - dt) {
            let line = String(format: "%.1f frame %.2f phase \(phase) \(session) nodes %d fps %.0f\n", Date().timeIntervalSince1970, now - last, actors.children.count + building.children.count, 1 / max(0.001, now - last))
            if let h = FileHandle(forWritingAtPath: "/tmp/bot.log") { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
        }
        last = now
        phaseTime += dt
        realClock += dt
        if phase == .playing { levelTime += dt }

        if let b = buffered {
            if phase == .playing && world.state == .idle {
                launch(b.dir, b.power)
            } else {
                buffered = b.time > dt ? (b.dir, b.power, b.time - dt) : nil
            }
        }
        autopilot(dt)
        let slow = aiming && slowLeft > 0
        slowLeft = aiming ? max(0, slowLeft - dt) : min(world.slowDuration, slowLeft + dt)
        let target = slow ? Config.slowScale : 1
        timeScale += (target - timeScale) * min(1, dt * 30)
        if abs(timeScale - target) < 0.01 { timeScale = target }

        let frozen = world.hitStop > 0
        let gameDt = frozen ? 0 : dt * timeScale
        clock += gameDt
        var part = 1.0
        if phase == .playing || phase == .dead { part = world.advance(gameDt) }
        if frozen { world.tickHitStop(dt) }
        if phase == .dead && phaseTime > Config.restartDelay { revive() }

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
            people[ObjectIdentifier(e)]?.pose(e, at: p, map: world.map, sight: world.sight, near: away.x < reach.x && away.y < reach.y, time: clock)
        }
        syncBullets(part)
        syncPickups()
        drawAim()

        let shown = phase == .playing && world.state != .dead
        for (i, c) in charges.enumerated() {
            let on = shown && i < world.maxEnergy
            c.back.isHidden = !on
            c.fill.isHidden = !on
            let x = at.x + (Double(i) - Double(world.maxEnergy - 1) / 2) * 15
            c.back.position = CGPoint(x: x, y: at.y - 30)
            c.fill.position = CGPoint(x: x - 5.5, y: at.y - 30)
            let part = min(1, max(0, world.energy - Double(i)))
            c.fill.xScale = max(0.001, part)
            c.fill.color = part >= 1 ? Config.cyan : .gray
        }
        let goal = shown && world.ammo > 0 ? world.target : nil
        marker.isHidden = goal == nil
        if let goal {
            marker.position = (goal.prev + (goal.pos - goal.prev) * part).cg
            marker.setScale((goal.radius + 11) / 32 * (1 + sin(realClock * 8) * 0.06))
        }

        slowBar.isHidden = !aiming
        slowBar.position = CGPoint(x: at.x, y: at.y - 40)
        slowBar.xScale = max(0.001, slowLeft / world.slowDuration)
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
                node.size = b.hostile ? CGSize(width: 22, height: 9) : CGSize(width: 30, height: 7)
                bulletNodes[id] = node
            }
            // Відбита куля міняє бік просто в польоті.
            node.color = b.hostile ? Config.pink : Config.gold
            node.zRotation = b.vel.angle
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
        if phase == .menu {
            // У меню камера сама гуляє будинком.
            pan += dt * 0.16
            look = clamped(world.map.size / 2 + Vec(sin(pan), cos(pan * 0.7)) * (world.map.size * 0.4))
        } else {
            look += (clamped(p + lead) - look) * (1 - exp(-Config.cameraEase * dt))
        }
        shake = max(0, shake - (shake * 9 + 4) * dt)
        let jolt = Settings.shaking ? shake : 0
        eye.position = CGPoint(x: look.x + Double.random(in: -1...1) * jolt, y: look.y + Double.random(in: -1...1) * jolt)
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

    private static var wait = 1.5
    private static var picked = false
    private func autopilot(_ dt: Double) {
        guard CommandLine.arguments.contains("-bot") else { return }
        Self.wait -= dt
        guard Self.wait <= 0 else { return }
        if phase == .menu {
            Self.wait = 1
            let level = CommandLine.arguments.compactMap { $0.hasPrefix("-start") ? Int($0.dropFirst(6)) : nil }.first
            start(.campaign(level ?? Save.shared.current))
        }
        if phase == .choosing, phaseTime > 1 {
            Self.wait = 2.5
            start(session.advance(with: session.offer()[0]))
        }
        guard phase == .playing, world.state == .idle, world.canDash else { return }
        Self.wait = 0.5
        let goal = world.enemies.min { simd_distance($0.pos, world.pos) < simd_distance($1.pos, world.pos) }?.pos ?? world.map.stairs?.center
        guard let goal else { return }
        if world.enemies.count % 3 == 1, world.ammo > 0, world.target != nil { world.shoot(at: goal); return }
        let path = world.map.path(world.pos, goal)
        var aim = path.first ?? goal
        for p in path where world.map.isClear(world.pos, p, Config.heroRadius - 1) { aim = p }
        launch(aim - world.pos, (simd_distance(aim, world.pos) + 10 - Config.dashShort) / (Config.dashLong - Config.dashShort))
    }
}

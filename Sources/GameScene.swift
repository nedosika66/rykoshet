import SpriteKit
import UIKit
import simd

/// Малювання, дотики, ефекти та екрани. Механіка живе у World.
final class GameScene: SKScene {
    private enum Phase { case playing, clearing, covering, choosing, over }
    private enum BitKind { case trail, scrap, ring }

    private struct Bit {
        let node: SKSpriteNode
        let kind: BitKind
        var vel = Vec.zero
        var life: Double
        let total: Double
        var spin = 0.0
        var size = 1.0
    }

    var insets = UIEdgeInsets.zero

    private let world = World()
    private let stage = SKNode()
    private let hud = SKNode()
    private let overlay = SKNode()
    private var phase = Phase.playing
    private var phaseTime = 0.0
    private var last = 0.0
    private var clock = 0.0
    private var timeScale = 1.0
    private var slowLeft = Config.slowDuration

    // Герой
    private let hero = SKSpriteNode(texture: Art.hero)
    private let heroShade = SKSpriteNode.shadow(Art.hero)
    private let scarf = SKShapeNode()
    private let scarfShade = SKShapeNode()
    private let slowBar = SKSpriteNode(color: Config.gold, size: CGSize(width: 44, height: 4))
    private var scarfPoints: [Vec] = []
    private var heading = Double.pi / 2
    private var squash = 0.0

    // Дотик
    private var touch: UITouch?
    private var dragFrom = CGPoint.zero
    private var dragTo = CGPoint.zero
    private var buffered: (dir: Vec, time: Double)?
    private var pressed: Int?

    // Ефекти та пули вузлів
    private var bits: [Bit] = []
    private var spare: [SKSpriteNode] = []
    private var dots: [SKSpriteNode] = []
    private var spareEnemies: [EnemyKind: [EnemyNode]] = [:]
    private var bulletNodes: [ObjectIdentifier: (SKSpriteNode, SKSpriteNode)] = [:]
    private var popups: [SKLabelNode] = []
    private var popupIndex = 0
    private var bolts: [SKShapeNode] = []
    private var boltIndex = 0
    private var shake = 0.0

    // Кімната та екрани
    private let frameLine = SKShapeNode()
    private let frameShade = SKShapeNode()
    private var blockNodes: [SKSpriteNode] = []
    private var hearts: [SKSpriteNode] = []
    private let scoreLabel = SKLabelNode(fontNamed: Config.font)
    private let roomLabel = SKLabelNode(fontNamed: Config.fontSmall)
    private let hint = SKLabelNode(fontNamed: Config.fontSmall)
    private var sheet = SKSpriteNode()
    private let sheetLabel = SKLabelNode(fontNamed: Config.font)
    private var cards: [(frame: CGRect, node: SKNode, upgrade: Upgrade)] = []

    private let lightTap = UIImpactFeedbackGenerator(style: .light)
    private let heavyTap = UIImpactFeedbackGenerator(style: .heavy)

    private var best: Int {
        get { UserDefaults.standard.integer(forKey: "best") }
        set { UserDefaults.standard.set(newValue, forKey: "best") }
    }

    // MARK: Старт

    override func didMove(to view: SKView) {
        guard stage.parent == nil else { return }
        backgroundColor = Config.back
        addChild(stage)
        addChild(hud)
        addChild(overlay)
        overlay.zPosition = 100

        hero.zPosition = 30
        heroShade.zPosition = 17
        stage.addChild(hero)
        stage.addChild(heroShade)
        for (node, color, z) in [(scarf, Config.gold, 29.0), (scarfShade, Config.shadow, 16.0)] {
            node.fillColor = color
            node.strokeColor = color
            node.lineWidth = 1
            node.lineJoin = .round
            node.zPosition = z
            stage.addChild(node)
        }
        scarfShade.alpha = Config.shadowAlpha
        scarfShade.position = Config.shadowOffset
        slowBar.zPosition = 41
        stage.addChild(slowBar)

        frameLine.strokeColor = Config.cream
        frameShade.strokeColor = Config.shadow
        frameShade.alpha = Config.shadowAlpha
        frameShade.position = Config.shadowOffset
        for (node, z) in [(frameLine, 4.0), (frameShade, 3.0)] {
            node.lineWidth = 4
            node.lineJoin = .miter
            node.zPosition = z
            stage.addChild(node)
        }

        hud.zPosition = 6
        for _ in 0..<Config.maxLives {
            let h = SKSpriteNode(texture: Art.heart)
            hearts.append(h)
            hud.addChild(h)
        }
        style(scoreLabel, 26, Config.cream)
        style(roomLabel, 15, Config.cream)
        roomLabel.horizontalAlignmentMode = .right
        style(hint, 18, Config.gold)
        hint.text = "Тягни, цілься, відпускай"
        [scoreLabel, roomLabel, hint].forEach(hud.addChild)

        for _ in 0..<10 {
            let l = SKLabelNode(fontNamed: Config.font)
            style(l, 30, Config.gold)
            l.zPosition = 45
            l.isHidden = true
            popups.append(l)
            stage.addChild(l)
        }
        for _ in 0..<6 {
            let b = SKShapeNode()
            b.strokeColor = Config.gold
            b.lineWidth = 5
            b.lineJoin = .miter
            b.zPosition = 34
            b.isHidden = true
            bolts.append(b)
            stage.addChild(b)
        }
        style(sheetLabel, 38, Config.back)
        sheetLabel.zPosition = 1

        world.onEvent = { [weak self] in self?.handle($0) }
        relayout(size: size, insets: insets, force: true)
        restart()
    }

    func relayout(size newSize: CGSize, insets newInsets: UIEdgeInsets, force: Bool = false) {
        guard force || newSize != size || newInsets != insets else { return }
        size = newSize
        insets = newInsets
        guard stage.parent != nil else { return }
        let w = Double(size.width), h = Double(size.height)
        world.lo = Vec(7, max(10, Double(insets.bottom)))
        world.hi = Vec(w - 7, h - max(10, Double(insets.top)))
        let rect = CGRect(x: world.lo.x - 2, y: world.lo.y - 2,
                          width: world.hi.x - world.lo.x + 4, height: world.hi.y - world.lo.y + 4)
        frameLine.path = CGPath(rect: rect, transform: nil)
        frameShade.path = frameLine.path

        let top = world.hi.y - 24
        for (i, heart) in hearts.enumerated() {
            heart.position = CGPoint(x: world.lo.x + 22 + Double(i % 3) * 25, y: top - Double(i / 3) * 23)
        }
        scoreLabel.position = CGPoint(x: w / 2, y: top)
        roomLabel.position = CGPoint(x: world.hi.x - 14, y: top)
        hint.position = CGPoint(x: w / 2, y: world.lo.y + 48)

        sheetLabel.removeFromParent()
        sheet.removeFromParent()
        sheet = SKSpriteNode(texture: Art.sheet(w, h + 60))
        sheet.zPosition = 50
        sheet.isHidden = true
        sheet.addChild(sheetLabel)
        overlay.addChild(sheet)
    }

    private func style(_ l: SKLabelNode, _ size: Double, _ color: UIColor) {
        l.fontSize = size
        l.fontColor = color
        l.verticalAlignmentMode = .center
        l.horizontalAlignmentMode = .center
    }

    // MARK: Кімнати

    private func restart() {
        clearOverlay()
        world.reset()
        timeScale = 1
        slowLeft = Config.slowDuration
        hint.isHidden = false
        openRoom()
        phase = .playing
    }

    private func openRoom() {
        for e in world.enemies { recycle(e) }
        for b in world.bullets { dropBullet(b) }
        while !bits.isEmpty { release(bits.removeLast().node) }
        world.nextRoom()
        for e in world.enemies {
            let node = spareEnemies[e.kind]?.popLast() ?? EnemyNode(kind: e.kind)
            node.isHidden = false
            if node.parent == nil { stage.addChild(node) }
            e.node = node
        }
        blockNodes.forEach { $0.removeFromParent() }
        blockNodes = []
        for b in world.blocks {
            let node = SKSpriteNode(texture: Art.blocks[b.style])
            node.position = b.center.cg
            node.zPosition = 12
            let shade = SKSpriteNode.shadow(Art.blocks[b.style])
            shade.zPosition = -1
            node.addChild(shade)
            stage.addChild(node)
            blockNodes.append(node)
        }
        heading = .pi / 2
        squash = 0
        buffered = nil
        scarfPoints = (0..<9).map { world.pos - Vec(0, Double($0) * 6) }
        refreshHud()
    }

    private func cover(_ middle: @escaping () -> Void) {
        phase = .covering
        sheetLabel.text = "Кімната \(world.room + 1)"
        let x = size.width / 2, h = size.height + 70
        sheet.isHidden = false
        sheet.position = CGPoint(x: x, y: size.height / 2 - h)
        let come = SKAction.move(to: CGPoint(x: x, y: size.height / 2), duration: 0.26)
        come.timingMode = .easeOut
        let leave = SKAction.move(to: CGPoint(x: x, y: size.height / 2 + h), duration: 0.26)
        leave.timingMode = .easeIn
        sheet.run(.sequence([come, .run(middle), .wait(forDuration: 0.4), leave, .run { [weak self] in
            self?.sheet.isHidden = true
            self?.phase = .playing
        }]))
    }

    private func refreshHud() {
        for (i, h) in hearts.enumerated() { h.isHidden = i >= world.lives }
        scoreLabel.text = "\(world.score)"
        roomLabel.text = "Кімната \(world.room)"
    }

    private func clearOverlay() {
        cards = []
        pressed = nil
        for n in overlay.children where n !== sheet { n.removeFromParent() }
    }

    private func label(_ text: String, _ size: Double, _ color: UIColor, _ at: CGPoint, bold: Bool = true) -> SKLabelNode {
        let l = SKLabelNode(fontNamed: bold ? Config.font : Config.fontSmall)
        style(l, size, color)
        l.text = text
        l.position = at
        l.zPosition = 2
        return l
    }

    private func paper(_ texture: SKTexture, at p: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = p
        let front = SKSpriteNode(texture: texture)
        front.zPosition = 1
        node.addChild(SKSpriteNode.shadow(texture))
        node.addChild(front)
        return node
    }

    private func popIn(_ node: SKNode, delay: Double) {
        node.setScale(0.01)
        let grow = SKAction.scale(to: 1.06, duration: 0.16)
        grow.timingMode = .easeOut
        node.run(.sequence([.wait(forDuration: delay), grow, .scale(to: 1, duration: 0.08)]))
    }

    private func showUpgrades() {
        phase = .choosing
        phaseTime = 0
        let w = min(360, Double(size.width) - 48), h = 104.0
        let midX = Double(size.width) / 2
        let midY = (world.lo.y + world.hi.y) / 2
        overlay.addChild(label("Обери підсилення", 26, Config.cream, CGPoint(x: midX, y: midY + 205)))
        let texture = Art.card(w, h)
        for (i, u) in world.offer().enumerated() {
            let p = CGPoint(x: midX, y: midY + 110 - Double(i) * 124)
            let node = paper(texture, at: p)
            let icon = SKSpriteNode(texture: Art.icon(u))
            icon.position.x = -w / 2 + 50
            icon.zPosition = 2
            let title = label(u.title, 21, Config.back, CGPoint(x: -w / 2 + 94, y: 14))
            let note = label(u.note, 14, Config.back, CGPoint(x: -w / 2 + 94, y: -15), bold: false)
            title.horizontalAlignmentMode = .left
            note.horizontalAlignmentMode = .left
            [icon, title, note].forEach(node.addChild)
            overlay.addChild(node)
            popIn(node, delay: Double(i) * 0.07)
            cards.append((CGRect(x: midX - w / 2, y: Double(p.y) - h / 2, width: w, height: h), node, u))
        }
    }

    private func showGameOver() {
        phase = .over
        phaseTime = 0
        let record = world.score > best
        if record { best = world.score }
        let w = min(320, Double(size.width) - 56), h = 300.0
        let node = paper(Art.card(w, h), at: CGPoint(x: Double(size.width) / 2, y: (world.lo.y + world.hi.y) / 2))
        node.addChild(label("Кінець гри", 24, Config.back, CGPoint(x: 0, y: 108)))
        node.addChild(label("\(world.score)", 54, Config.red, CGPoint(x: 0, y: 48)))
        node.addChild(label(record ? "Новий рекорд!" : "Рекорд: \(best)", 19, Config.back, CGPoint(x: 0, y: -8), bold: record))
        let button = paper(Art.button(w - 70, 66), at: CGPoint(x: 0, y: -88))
        button.zPosition = 2
        button.addChild(label("Ще раз", 24, Config.back, .zero))
        node.addChild(button)
        overlay.addChild(node)
        popIn(node, delay: 0.25)
    }

    // MARK: Дотики

    private var drag: Vec { Vec(dragTo) - Vec(dragFrom) }
    private var aiming: Bool {
        phase == .playing && touch != nil && world.state == .idle && drag.len >= Config.minDrag
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touch == nil, let t = touches.first else { return }
        let p = t.location(in: self)
        if phase == .over {
            if phaseTime > 0.5 { restart() }
            return
        }
        touch = t
        dragFrom = p
        dragTo = p
        if phase == .choosing, phaseTime > 0.35 {
            pressed = cards.firstIndex { $0.frame.contains(p) }
            if let pressed { cards[pressed].node.run(.scale(to: 0.95, duration: 0.06)) }
        }
        lightTap.prepare()
        heavyTap.prepare()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let t = touch, touches.contains(t) { dragTo = t.location(in: self) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        dragTo = t.location(in: self)
        if phase == .playing, drag.len >= Config.minDrag {
            if world.state == .idle { launch(drag) } else { buffered = (drag, Config.inputBuffer) }
        }
        touch = nil
        if phase == .choosing, let i = pressed {
            pressed = nil
            if cards[i].frame.contains(dragTo) {
                world.apply(cards[i].upgrade)
                cover { [weak self] in
                    self?.clearOverlay()
                    self?.openRoom()
                }
            } else {
                cards[i].node.run(.scale(to: 1, duration: 0.06))
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touch, touches.contains(t) else { return }
        touch = nil
        if let i = pressed { cards[i].node.run(.scale(to: 1, duration: 0.06)) }
        pressed = nil
    }

    private func launch(_ direction: Vec) {
        buffered = nil
        slowLeft = Config.slowDuration
        timeScale = 1
        hint.isHidden = true
        world.launch(direction)
    }

    // MARK: Події світу

    private func handle(_ event: GameEvent) {
        switch event {
        case let .trail(a, b):
            for k in [0.5, 1.0] { addTrail(a + (b - a) * k) }
        case let .bounce(p, n):
            lightTap.impactOccurred()
            squash = 1
            shake = max(shake, Config.shakeBounce)
            addRing(p, 70, Config.cream)
            addScraps(p, n * 130, 5, [Config.cream])
        case let .blocked(p):
            lightTap.impactOccurred()
            squash = 1
            shake = max(shake, Config.shakeBounce)
            addRing(p, 45, Config.gold)
        case let .kill(e, combo, points):
            heavyTap.impactOccurred()
            shake = max(shake, Config.shakeKill + Double(min(combo, 6)))
            addScraps(e.pos, world.vel * 0.16, Config.scrapsPerKill, [Config.red, Config.red, Config.cream])
            addRing(e.pos, 52, Config.red)
            popup(combo > 1 ? "×\(combo)" : "+\(points)", at: e.pos, size: combo > 1 ? 30 + Double(min(combo, 8)) * 4 : 22)
            recycle(e)
            refreshHud()
        case let .blast(p, r):
            addRing(p, r, Config.gold)
            addScraps(p, .zero, 8, [Config.gold])
        case let .bolt(a, b):
            addBolt(a, b)
        case let .shot(b):
            let node = take(Art.bullet, nil, z: 22)
            let shade = take(Art.bullet, Config.shadow, z: 17)
            shade.alpha = Config.shadowAlpha
            bulletNodes[ObjectIdentifier(b)] = (node, shade)
        case let .bulletGone(b):
            addScraps(b.pos, .zero, 4, [Config.red])
            dropBullet(b)
        case .hurt:
            shake = Config.shakeHurt
            addRing(world.pos, 100, Config.red)
            addScraps(world.pos, .zero, 14, [Config.cream, Config.gold])
            refreshHud()
        case .died:
            showGameOver()
        case .cleared:
            phase = .clearing
            phaseTime = 0
        }
    }

    // MARK: Кадр

    override func update(_ now: TimeInterval) {
        let dt = last == 0 ? 0 : min(Config.maxFrame, max(0, now - last))
        last = now
        phaseTime += dt

        if let b = buffered {
            if phase == .playing && world.state == .idle {
                launch(b.dir)
            } else {
                buffered = b.time > dt ? (b.dir, b.time - dt) : nil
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
        if phase == .playing || phase == .clearing { part = world.advance(gameDt) }
        if frozen { world.tickHitStop(dt) }

        if phase == .clearing && phaseTime > Config.clearPause && world.state == .idle {
            if world.room % Config.upgradeEvery == 0 {
                showUpgrades()
            } else {
                cover { [weak self] in self?.openRoom() }
            }
        }

        let at = world.prev + (world.pos - world.prev) * part
        drawHero(at, gameDt)
        drawAim()
        for e in world.enemies {
            e.node?.pose(e, at: e.prev + (e.pos - e.prev) * part, hero: at, time: clock)
        }
        for b in world.bullets {
            guard let (node, shade) = bulletNodes[ObjectIdentifier(b)] else { continue }
            let p = b.prev + (b.pos - b.prev) * part
            node.position = p.cg
            node.zRotation = clock * 6
            shade.position = CGPoint(x: p.x + Double(Config.shadowOffset.x), y: p.y + Double(Config.shadowOffset.y))
            shade.zRotation = node.zRotation
        }
        updateBits(gameDt)

        shake = max(0, shake - (shake * 9 + 4) * dt)
        stage.position = CGPoint(x: Double.random(in: -1...1) * shake, y: Double.random(in: -1...1) * shake)
    }

    private func drawHero(_ p: Vec, _ dt: Double) {
        let speed = world.vel.len
        if aiming {
            heading = drag.angle
        } else if speed > 60 {
            heading = world.vel.angle
        }
        squash = max(0, squash - dt * 11)
        let rush = min(1, speed / Config.dashSpeed)
        let breath = sin(clock * 4) * 0.025 * (1 - rush)
        let long = (1 + Config.stretch * rush) * (1 - 0.45 * squash) + breath
        let wide = (1 - Config.stretch * 0.55 * rush) * (1 + 0.4 * squash) - breath
        let visible = world.isOver ? false : world.safeTime <= 0 || world.state != .idle || Int(clock * 12) % 2 == 0
        for node in [hero, heroShade] {
            node.zRotation = heading
            node.xScale = long
            node.yScale = wide
            node.isHidden = !visible
        }
        hero.position = p.cg
        heroShade.position = CGPoint(x: p.x + Double(Config.shadowOffset.x), y: p.y + Double(Config.shadowOffset.y))
        scarf.isHidden = !visible
        scarfShade.isHidden = !visible
        drawScarf(neck: p - Vec(angle: heading) * 9, dt)

        slowBar.isHidden = !aiming
        slowBar.position = CGPoint(x: p.x, y: p.y - 38)
        slowBar.xScale = max(0.001, slowLeft / Config.slowDuration)
    }

    /// Ланцюжок точок, що тягнеться за шиєю, обведений стрічкою, яка ширшає до кінця.
    private func drawScarf(neck: Vec, _ dt: Double) {
        guard scarfPoints.count > 2 else { return }
        scarfPoints[0] = neck
        for i in 1..<scarfPoints.count {
            let flutter = Vec(sin(clock * 9 + Double(i) * 0.9) * 26, cos(clock * 7 + Double(i) * 0.8) * 16 - 34)
            var q = scarfPoints[i] + flutter * dt
            let d = q - scarfPoints[i - 1]
            if d.len > 6.5 { q = scarfPoints[i - 1] + d.unit * 6.5 }
            scarfPoints[i] = q
        }
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        let n = scarfPoints.count
        for i in 0..<n {
            let a = scarfPoints[max(0, i - 1)], b = scarfPoints[min(n - 1, i + 1)]
            let side = (b - a).unit.side * (2.6 + Double(i) * 0.42)
            left.append((scarfPoints[i] + side).cg)
            right.append((scarfPoints[i] - side).cg)
        }
        let notch = (scarfPoints[n - 1] + (scarfPoints[n - 2] - scarfPoints[n - 1]) * 0.8).cg
        let path = CGMutablePath()
        path.addLines(between: left + [notch] + right.reversed())
        path.closeSubpath()
        scarf.path = path
        scarfShade.path = path
    }

    private func drawAim() {
        var used = 0
        if aiming {
            world.preview(drag) { p, bounce in
                if used == dots.count {
                    let d = SKSpriteNode(texture: Art.dot)
                    d.colorBlendFactor = 1
                    d.zPosition = 28
                    stage.addChild(d)
                    dots.append(d)
                }
                let d = dots[used]
                d.isHidden = false
                d.position = p.cg
                d.color = bounce == 0 ? Config.cream : Config.gold
                d.setScale(0.34 - Double(bounce) * 0.07)
                used += 1
            }
        }
        for i in used..<dots.count { dots[i].isHidden = true }
    }

    // MARK: Ефекти

    private func take(_ texture: SKTexture, _ color: UIColor?, z: Double) -> SKSpriteNode {
        let node: SKSpriteNode
        if let old = spare.popLast() {
            node = old
        } else {
            node = SKSpriteNode()
            stage.addChild(node)
        }
        node.setScale(1)
        node.texture = texture
        node.size = texture.size()
        node.color = color ?? .white
        node.colorBlendFactor = color == nil ? 0 : 1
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

    private func recycle(_ e: Enemy) {
        guard let node = e.node else { return }
        node.isHidden = true
        spareEnemies[e.kind, default: []].append(node)
        e.node = nil
    }

    private func dropBullet(_ b: Bullet) {
        guard let (node, shade) = bulletNodes.removeValue(forKey: ObjectIdentifier(b)) else { return }
        release(node)
        release(shade)
    }

    private func addTrail(_ p: Vec) {
        let node = take(Art.dot, Config.gold, z: 15)
        node.position = p.cg
        let size = Config.trailRadius / 11.5
        node.setScale(size)
        bits.append(Bit(node: node, kind: .trail, life: Config.trailTime, total: Config.trailTime, size: size))
    }

    private func addRing(_ p: Vec, _ radius: Double, _ color: UIColor) {
        let node = take(Art.rings[0], color, z: 14)
        node.position = p.cg
        node.setScale(radius / Art.ringRadius)
        bits.append(Bit(node: node, kind: .ring, life: 0.38, total: 0.38))
    }

    private func addScraps(_ p: Vec, _ push: Vec, _ count: Int, _ colors: [UIColor]) {
        for i in 0..<count {
            let node = take(Art.scraps[i % Art.scraps.count], colors[i % colors.count], z: 35)
            node.position = p.cg
            let life = Double.random(in: 0.45...0.95)
            let v = Vec(angle: Double.random(in: 0...(2 * .pi))) * Double.random(in: 60...300) + push
            bits.append(Bit(node: node, kind: .scrap, vel: v, life: life, total: life,
                            spin: Double.random(in: -12...12), size: Double.random(in: 0.7...1.4)))
        }
    }

    private func updateBits(_ dt: Double) {
        guard dt > 0 else { return }
        var i = 0
        while i < bits.count {
            bits[i].life -= dt
            if bits[i].life <= 0 {
                release(bits[i].node)
                bits.swapAt(i, bits.count - 1)
                bits.removeLast()
                continue
            }
            let node = bits[i].node
            let left = bits[i].life / bits[i].total
            switch bits[i].kind {
            case .trail:
                node.setScale(bits[i].size * left)
            case .ring:
                node.texture = Art.rings[min(Art.rings.count - 1, Int((1 - left) * Double(Art.rings.count)))]
            case .scrap:
                bits[i].vel *= max(0, 1 - 2.4 * dt)
                bits[i].vel.y -= 260 * dt
                node.position.x += bits[i].vel.x * dt
                node.position.y += bits[i].vel.y * dt
                node.zRotation += bits[i].spin * dt
                let s = bits[i].size * min(1, left * 3)
                node.xScale = s * cos(bits[i].life * bits[i].spin)
                node.yScale = s
            }
            i += 1
        }
    }

    private func popup(_ text: String, at p: Vec, size fontSize: Double) {
        let l = popups[popupIndex]
        popupIndex = (popupIndex + 1) % popups.count
        l.removeAllActions()
        l.text = text
        l.fontSize = fontSize
        l.isHidden = false
        l.position = CGPoint(x: min(world.hi.x - 40, max(world.lo.x + 40, p.x)), y: min(world.hi.y - 60, p.y + 26))
        l.setScale(0.3)
        let grow = SKAction.scale(to: 1.25, duration: 0.09)
        grow.timingMode = .easeOut
        l.run(.sequence([grow, .scale(to: 1, duration: 0.07),
                         .moveBy(x: 0, y: 16, duration: 0.35), .scale(to: 0.01, duration: 0.12), .hide()]))
    }

    private func addBolt(_ a: Vec, _ b: Vec) {
        let node = bolts[boltIndex]
        boltIndex = (boltIndex + 1) % bolts.count
        let path = CGMutablePath()
        path.move(to: a.cg)
        let side = (b - a).unit.side
        for i in 1..<7 {
            let off = (i % 2 == 0 ? 1.0 : -1.0) * Double.random(in: 5...13)
            path.addLine(to: (a + (b - a) * (Double(i) / 7) + side * off).cg)
        }
        path.addLine(to: b.cg)
        node.path = path
        node.isHidden = false
        node.removeAllActions()
        node.run(.sequence([.wait(forDuration: 0.2), .hide()]))
    }
}

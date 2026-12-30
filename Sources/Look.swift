import SpriteKit
import UIKit
import simd

/// Текстури з атласу та спільні шари. Усі спрайти приготовані у 3x.
enum Look {
    private static let atlas = SKTextureAtlas(named: "Sprites")
    private static var cache: [String: SKTexture] = [:]

    enum Z {
        static let floor = 0.0, rug = 1.0, light = 2.0, shade = 3.0, decal = 4.0, pickup = 6.0
        static let propShade = 7.0, prop = 8.0, door = 9.0, cone = 10.0, bodyShade = 11.0, enemy = 12.0
        static let hero = 16.0, wall = 20.0, neon = 21.0, bullet = 22.0, fx = 24.0, aim = 26.0, text = 30.0
    }

    static func texture(_ name: String) -> SKTexture {
        if let t = cache[name] { return t }
        let t = atlas.textureNamed(name)
        cache[name] = t
        return t
    }

    static func size(_ name: String) -> CGSize {
        let s = texture(name).size()
        return CGSize(width: s.width / 3, height: s.height / 3)
    }

    static func sprite(_ name: String, z: Double, tint: UIColor? = nil, alpha: Double = 1, glow: Bool = false) -> SKSpriteNode {
        let s = SKSpriteNode(texture: texture(name), size: size(name))
        s.zPosition = z
        s.alpha = alpha
        if let tint {
            s.color = tint
            s.colorBlendFactor = 1
        }
        if glow { s.blendMode = .add }
        return s
    }

    static func text(_ string: String, _ size: Double, _ color: UIColor) -> Caption {
        let l = Caption()
        l.write(string, size, color)
        return l
    }

    /// Готує картинки екранів заздалегідь, щоб гра не смикалась посеред бою.
    static func warmUp() {
        atlas.preload {}
        for u in Upgrade.allCases { _ = symbol(u.info.symbol, 34, .white) }
    }

    static func plate(_ size: CGSize, _ color: UIColor) -> SKSpriteNode {
        let area = CGRect(x: 0, y: 0, width: size.width + 40, height: size.height + 40)
        let image = UIGraphicsImageRenderer(size: area.size).image { c in
            let path = UIBezierPath(roundedRect: area.insetBy(dx: 20, dy: 20), cornerRadius: 18)
            path.lineWidth = 4
            c.cgContext.setShadow(offset: .zero, blur: 16, color: color.cgColor)
            Config.ink.setFill()
            path.fill()
            color.setStroke()
            path.stroke()
        }
        return SKSpriteNode(texture: SKTexture(image: image))
    }

    static func symbol(_ name: String, _ size: Double, _ color: UIColor) -> SKSpriteNode {
        let key = "symbol." + name
        if cache[key] == nil {
            let config = UIImage.SymbolConfiguration(pointSize: size, weight: .black)
            if let icon = UIImage(systemName: name, withConfiguration: config)?.withTintColor(color, renderingMode: .alwaysOriginal) {
                let flat = UIGraphicsImageRenderer(size: icon.size).image { _ in icon.draw(at: .zero) }
                cache[key] = SKTexture(image: flat)
            }
        }
        return SKSpriteNode(texture: cache[key])
    }

    // MARK: Будівля

    /// Нерухома частина поверху: підлога, стіни, тіні, світло, вивіски.
    static func building(_ map: Map) -> (node: SKNode, dance: [SKSpriteNode]) {
        let root = SKNode()
        var dance: [SKSpriteNode] = []
        let t = Config.tile
        let neon = UIColor(hex: map.plan.neon), wall = UIColor(hex: map.plan.wall)

        // Над прірвою тіні від будинку немає.
        let abyss = map.gaps.contains(true) && map.plan.gapArt.isEmpty
        if !abyss {
            let under = sprite("soft_box", z: -2, tint: .black, alpha: 0.65)
            under.size = CGSize(width: map.size.x * 1.62, height: map.size.y * 1.62)
            under.position = (map.size / 2).cg
            root.addChild(under)
        }

        for i in 0..<(map.cols * map.rows) {
            let p = map.center(i)
            if map.walls[i] || map.gaps[i] {
                let gap = map.gaps[i]
                if !gap || !map.plan.gapArt.isEmpty {
                    let block = sprite(gap ? map.plan.gapArt : map.plan.wallArt, z: gap ? Z.floor : Z.wall, tint: gap ? UIColor(hex: 0x2F8CF0) : wall)
                    block.size = CGSize(width: t + 0.4, height: t + 0.4)
                    block.position = p.cg
                    root.addChild(block)
                }
                let c = i % map.cols
                let sides: [(Int, Vec, Bool)] = [(c > 0 ? i - 1 : -1, Vec(-1, 0), true), (c < map.cols - 1 ? i + 1 : -1, Vec(1, 0), true),
                                                 (i - map.cols, Vec(0, 1), false), (i + map.cols, Vec(0, -1), false)]
                for (n, d, upright) in sides where !map.isWall(n) && !map.gaps[n] {
                    let line = sprite("neon", z: gap ? Z.rug : Z.neon, tint: neon, alpha: map.plan.neonPower, glow: true)
                    line.position = (p + d * (t / 2 - 2)).cg
                    line.zRotation = upright ? .pi / 2 : 0
                    root.addChild(line)
                }
                continue
            }
            let style = map.style(i)
            var art = map.dance[i] ? "floor_dance" : style.floor
            if art == "floor_wood" && (i / map.cols + i) % 3 == 0 { art = "floor_wood2" }
            let tile = sprite(art, z: Z.floor, tint: UIColor(hex: style.color))
            tile.size = CGSize(width: t + 0.4, height: t + 0.4)
            tile.position = p.cg
            root.addChild(tile)
            if map.dance[i] { dance.append(tile) }

            // Світло падає згори ліворуч, тож стіна кидає тінь униз і праворуч.
            if map.isWall(i - map.cols) {
                let s = sprite("shade_top", z: Z.shade, tint: .black, alpha: 0.5)
                s.position = CGPoint(x: p.x, y: p.y + t / 2 - Double(s.size.height) / 2)
                root.addChild(s)
            }
            if map.isWall(i - 1) {
                let s = sprite("shade_side", z: Z.shade, tint: .black, alpha: 0.4)
                s.position = CGPoint(x: p.x - t / 2 + Double(s.size.width) / 2, y: p.y)
                root.addChild(s)
            }
        }

        for cells in map.roomCells where cells.count > 8 {
            let spots = cells.map(map.center)
            let lo = spots.reduce(spots[0]) { simd_min($0, $1) }, hi = spots.reduce(spots[0]) { simd_max($0, $1) }
            let light = sprite("soft", z: Z.light, tint: UIColor(hex: 0xFFF3DC), alpha: map.plan.outdoor ? 0.2 : 0.34, glow: true)
            light.size = CGSize(width: (hi.x - lo.x + t) * 1.25, height: (hi.y - lo.y + t) * 1.25)
            light.position = ((lo + hi) / 2).cg
            root.addChild(light)
        }

        for rug in map.plan.rugs {
            for y in 0..<rug.height {
                for x in 0..<rug.width {
                    let col = x == 0 ? 0 : x == rug.width - 1 ? 2 : 1, row = y == 0 ? 0 : y == rug.height - 1 ? 2 : 1
                    let i = (rug.row + y) * map.cols + rug.col + x
                    guard !map.isWall(i) else { continue }
                    let s = sprite("\(rug.art)_\(row * 3 + col)", z: Z.rug, alpha: 0.8)
                    s.position = map.center(i).cg
                    root.addChild(s)
                }
            }
        }

        for (index, pos) in map.signs {
            let plan = map.plan.signs[index]
            let color = UIColor(hex: plan.color)
            let s = sprite(plan.art, z: Z.neon + 0.5, glow: true)
            s.position = pos.cg
            let pool = sprite("soft", z: Z.light + 0.5, tint: color, alpha: 0.55, glow: true)
            pool.size = CGSize(width: 260, height: 190)
            pool.position = CGPoint(x: pos.x, y: pos.y - 50)
            root.addChild(s)
            root.addChild(pool)
            let blink = SKAction.sequence([
                .wait(forDuration: 2.2 + Double(index) * 1.3, withRange: 2), .fadeAlpha(to: 0.35, duration: 0.04),
                .fadeAlpha(to: 1, duration: 0.05), .wait(forDuration: 0.07), .fadeAlpha(to: 0.5, duration: 0.03), .fadeAlpha(to: 1, duration: 0.09)
            ])
            s.run(.repeatForever(blink))
        }
        return (root, dance)
    }

    /// Двері, скло чи меблі разом із тінню.
    static func thing(_ t: Thing) -> SKNode {
        let node = SKNode()
        node.position = t.center.cg
        let art: String, z: Double
        switch t.kind {
        case .door: (art, z) = ("door", Z.door)
        case .glass: (art, z) = ("glass", Z.door)
        case let .prop(p):
            let pick = p.variants > 0 ? "_\(Int(t.center.x * 3 + t.center.y * 7) / 22 % p.variants)" : ""
            (art, z) = (p.art + pick, Z.prop)
            if p.glows {
                let light = sprite("soft", z: Z.light + 0.6, tint: UIColor(hex: 0xFFE9A8), alpha: 0.6, glow: true)
                light.size = CGSize(width: 280, height: 280)
                node.addChild(light)
            }
        }
        let body = sprite(art, z: z)
        body.zRotation = t.flat ? 0 : .pi / 2
        body.name = "body"
        let shade = sprite("soft_box", z: Z.propShade, tint: .black, alpha: t.isGlass ? 0.18 : 0.5)
        shade.size = CGSize(width: t.half.x * 2 + 22, height: t.half.y * 2 + 22)
        shade.position = CGPoint(x: 5, y: -6)
        node.addChild(shade)
        node.addChild(body)
        return node
    }
}

/// Жирний широкий напис із суцільною темною тінню.
final class Caption: SKLabelNode {
    private var shade: SKLabelNode?

    override var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode {
        didSet { shade?.horizontalAlignmentMode = horizontalAlignmentMode }
    }

    func write(_ string: String, _ size: Double, _ color: UIColor) {
        let font = UIFont.systemFont(ofSize: size, weight: .black, width: .expanded)
        let back = shade ?? SKLabelNode()
        if shade == nil {
            shade = back
            back.zPosition = -0.5
            addChild(back)
        }
        back.position = CGPoint(x: max(1.5, size * 0.07), y: -max(1.5, size * 0.07))
        back.horizontalAlignmentMode = horizontalAlignmentMode
        back.verticalAlignmentMode = .center
        verticalAlignmentMode = .center
        attributedText = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        back.attributedText = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: Config.ink])
    }
}

/// Людина згори: тіло погойдується від кроків, тінь лежить під ним.
final class PersonNode: SKNode {
    private let body: SKSpriteNode
    private let shade: SKSpriteNode
    private var bat: SKSpriteNode?
    private var stars: [SKSpriteNode] = []
    private var pips: [SKSpriteNode] = []
    private let mark = Look.text("!", 26, Config.gold)
    private let cone = SKShapeNode()
    private let laser = SKSpriteNode(color: Config.pink, size: CGSize(width: 100, height: 2))
    private let kind: EnemyKind?
    private let big: Double

    init(_ kind: EnemyKind?, health: Int = 0) {
        self.kind = kind
        let art = kind?.art ?? "hero"
        big = kind == .boss ? 1.6 : 1.12
        body = Look.sprite(art, z: kind == nil ? Look.Z.hero : Look.Z.enemy)
        shade = Look.sprite("soft", z: Look.Z.bodyShade, tint: .black, alpha: 0.8)
        shade.size = CGSize(width: 58 * big, height: 58 * big)
        shade.position = CGPoint(x: 4, y: -5)
        super.init()
        addChild(shade)
        addChild(body)
        if kind == .shield {
            let plate = Look.sprite("shield", z: 0.5)
            plate.position = CGPoint(x: 19, y: 0)
            body.addChild(plate)
        }
        if kind == .sniper {
            laser.anchorPoint = CGPoint(x: 0, y: 0.5)
            laser.zPosition = Look.Z.bullet
            laser.blendMode = .add
            laser.isHidden = true
            addChild(laser)
        }
        if kind == .bat {
            let b = Look.sprite("bat", z: 0.5)
            b.anchorPoint = CGPoint(x: 0.08, y: 0.5)
            b.position = CGPoint(x: 13, y: -9)
            body.addChild(b)
            bat = b
        }
        if kind != nil {
            cone.lineWidth = 0
            cone.zPosition = Look.Z.cone
            cone.blendMode = .add
            addChild(cone)
            mark.position = CGPoint(x: 0, y: 34 * big)
            mark.zPosition = Look.Z.text
            mark.isHidden = true
            addChild(mark)
            for _ in 0..<3 {
                let s = Look.sprite("star", z: Look.Z.fx, tint: Config.gold)
                s.isHidden = true
                stars.append(s)
                addChild(s)
            }
        }
        if kind == .boss {
            for i in 0..<health {
                let p = Look.sprite("dot", z: Look.Z.text, tint: Config.pink)
                p.size = CGSize(width: 9, height: 9)
                p.position = CGPoint(x: (Double(i) - Double(health - 1) / 2) * 13, y: 36)
                pips.append(p)
                addChild(p)
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    func poseHero(_ p: Vec, facing: Double, rush: Double, squash: Double, time: Double) {
        position = p.cg
        body.zRotation = facing + sin(time * 34) * 0.10 * rush
        body.xScale = big * (1 + Config.stretch * rush) * (1 - 0.35 * squash)
        body.yScale = big * (1 - Config.stretch * 0.5 * rush) * (1 + 0.3 * squash) + sin(time * 4) * 0.02
    }

    func alert() {
        mark.removeAllActions()
        mark.isHidden = false
        mark.setScale(0.2)
        mark.run(.sequence([.scale(to: 1.3, duration: 0.08), .scale(to: 1, duration: 0.08), .wait(forDuration: 0.5), .hide()]))
    }

    func pose(_ e: Enemy, at p: Vec, map: Map, sight: Double, near: Bool, time: Double) {
        position = p.cg
        let stride = min(1, e.vel.len / 60)
        let foot = sin(e.walked * 0.21)
        body.zRotation = e.facing + foot * 0.13 * stride
        let ready = e.windup.map { max(0, 1 - $0 / Config.shotWindup) } ?? 0
        body.xScale = big * (1 + abs(foot) * 0.06 * stride + ready * 0.12)
        body.yScale = big * (1 - abs(foot) * 0.05 * stride + ready * 0.12)
        let sway = Vec(angle: e.facing + .pi / 2) * (foot * 1.6 * stride)
        body.position = sway.cg
        if e.shield > 0 && Int(time * 30) % 2 == 0 {
            body.color = .white
            body.colorBlendFactor = 0
            body.alpha = 0.45
        } else {
            body.alpha = 1
        }
        if kind == .sniper {
            // Промінь попереджає, куди полетить куля.
            laser.isHidden = e.windup == nil
            laser.size = CGSize(width: map.look(p, Vec(angle: e.facing), Config.sniperRange * 1.3), height: 1.5 + ready * 1.5)
            laser.zRotation = e.facing
        }
        if let w = e.windup, kind?.isMelee != true {
            body.color = Config.pink
            body.colorBlendFactor = Int(w * 24) % 2 == 0 ? 0.45 : 0
        } else {
            body.colorBlendFactor = 0
        }
        if let bat {
            let target = e.windup != nil ? 1.5 : e.rest > Config.batRest - 0.16 ? -1.1 : 0.55
            bat.zRotation += (target - bat.zRotation) * 0.35
        }
        for (i, s) in stars.enumerated() {
            s.isHidden = e.stun <= 0
            let a = time * 5 + Double(i) * 2.1
            s.position = CGPoint(x: cos(a) * 17, y: 12 + sin(a) * 8)
        }
        for (i, pip) in pips.enumerated() { pip.isHidden = i >= e.health || e.mood != .attack }
        drawCone(e, p, map, kind == .sniper ? sight * Config.sniperSight : sight, visible: near && e.stun <= 0 && kind != .boss)
    }

    private func drawCone(_ e: Enemy, _ p: Vec, _ map: Map, _ sight: Double, visible: Bool) {
        cone.isHidden = !visible
        guard visible else { return }
        let path = CGMutablePath()
        path.move(to: .zero)
        let rays = 14
        for i in 0...rays {
            let dir = Vec(angle: e.facing + (Double(i) / Double(rays) * 2 - 1) * Config.sightAngle)
            path.addLine(to: (dir * map.look(p, dir, sight)).cg)
        }
        path.closeSubpath()
        cone.path = path
        let color: UIColor = e.mood == .attack ? Config.pink : e.mood == .search ? Config.gold : .white
        cone.fillColor = color.withAlphaComponent(e.mood == .patrol ? 0.16 : 0.24)
    }
}

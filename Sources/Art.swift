import SpriteKit
import UIKit

/// Усі паперові фігури малюються один раз у текстури й далі лише перевикористовуються.
enum Art {
    static let hero = make(72, 56) { _ in
        fill(Config.cream) { p in                       // хвіст
            p.move(to: CGPoint(x: 26, y: 28))
            p.addCurve(to: CGPoint(x: 1, y: 28), controlPoint1: CGPoint(x: 18, y: 12), controlPoint2: CGPoint(x: 8, y: 16))
            p.addCurve(to: CGPoint(x: 26, y: 28), controlPoint1: CGPoint(x: 8, y: 40), controlPoint2: CGPoint(x: 18, y: 44))
        }
        polygon(Config.gold, [(1, 28), (9, 20), (7, 28), (9, 36)])
        polygon(Config.cream, [(68, 28), (50, 13), (45, 13), (29, 2), (27, 20), (23, 28),
                               (27, 36), (29, 54), (45, 43), (50, 43)])
        polygon(Config.gold, [(40, 14), (32, 7), (31, 17)])
        polygon(Config.gold, [(40, 42), (32, 49), (31, 39)])
        polygon(Config.gold, [(22, 17), (29, 18), (31, 28), (29, 38), (22, 39), (24, 28)])
        circle(Config.back, 48, 22, 2.8)
        circle(Config.back, 48, 34, 2.8)
        circle(Config.back, 66, 28, 3.2)
    }

    static let chaser = make(48, 48) { _ in
        var pts: [(Double, Double)] = []
        for i in 0..<18 {
            let a = Double(i) / 18 * 2 * .pi
            let r = i % 2 == 0 ? (i % 4 == 0 ? 23.0 : 21.0) : 16.5
            pts.append((24 + cos(a) * r, 24 + sin(a) * r))
        }
        polygon(Config.red, pts)
        polygon(Config.back, [(16, 31), (20, 34), (24, 31), (28, 34), (32, 31), (28, 38), (20, 38)])
    }

    static let shooter = make(48, 48) { _ in
        polygon(Config.red, [(24, 4), (41, 13), (43, 33), (30, 44), (12, 42), (4, 27), (9, 11)])
        circle(Config.back, 24, 34, 3.5)
    }

    static let shieldman = make(48, 48) { _ in
        polygon(Config.red, [(10, 6), (37, 4), (43, 11), (42, 38), (35, 43), (11, 42), (5, 35), (6, 12)])
        polygon(Config.back, [(15, 33), (33, 32), (33, 35), (15, 36)])
    }

    static let gun = make(20, 16) { _ in
        polygon(Config.red, [(0, 2), (16, 3), (16, 13), (0, 14)])
        polygon(Config.back, [(15, 1), (20, 0), (20, 16), (15, 15)])
    }

    static let plate = make(18, 56) { _ in
        polygon(Config.gold, [(1, 1), (9, 6), (16, 18), (17, 29), (15, 41), (8, 51), (1, 55), (6, 40), (8, 28), (6, 15)])
    }

    static let eye = make(13, 13) { _ in circle(Config.cream, 6.5, 6.5, 6.2) }
    static let pupil = make(7, 7) { _ in circle(Config.back, 3.5, 3.5, 3.2) }
    static let bullet = make(18, 18) { _ in
        polygon(Config.red, [(9, 0), (16, 3), (18, 10), (13, 17), (5, 17), (0, 11), (2, 3)])
        circle(Config.cream, 9, 9, 3)
    }

    // Білі заготовки фарбуються кольором спрайта.
    static let dot = make(24, 24) { _ in circle(.white, 12, 12, 11.5) }
    static let scraps = [
        make(12, 12) { _ in polygon(.white, [(1, 11), (6, 0), (11, 9)]) },
        make(12, 12) { _ in polygon(.white, [(1, 2), (10, 1), (11, 9), (2, 11)]) },
        make(14, 6) { _ in polygon(.white, [(0, 1), (13, 0), (14, 5), (1, 6)]) }
    ]

    static let ringRadius = 58.0
    static let rings: [SKTexture] = (0..<14).map { i in
        let t = (Double(i) + 0.5) / 14
        let width = 13 * (1 - t) + 0.6
        let radius = (ringRadius - 2) * (1 - pow(1 - t, 2.2)) + 2
        return make(120, 120) { c in
            c.setStrokeColor(UIColor.white.cgColor)
            c.setLineWidth(width)
            let r = max(1, radius - width / 2)
            c.strokeEllipse(in: CGRect(x: 60 - r, y: 60 - r, width: r * 2, height: r * 2))
        }
    }

    static let heart = make(22, 20) { _ in heartShape(Config.gold, 0, 0, 1) }

    static let blocks: [SKTexture] = Config.blockSizes.map { s in
        let w = Double(s.width), h = Double(s.height)
        return make(w, h) { c in
            polygon(Config.gold, [(0, 2), (w * 0.4, 0), (w, 1), (w - 1, h * 0.6), (w, h), (w * 0.55, h - 1), (1, h), (1, h * 0.4)])
            c.setStrokeColor(Config.back.cgColor)
            c.setLineWidth(2)
            c.setLineDash(phase: 0, lengths: [6, 5])
            c.stroke(CGRect(x: 7, y: 7, width: w - 14, height: h - 14))
        }
    }

    static func card(_ w: Double, _ h: Double) -> SKTexture {
        make(w, h) { _ in
            polygon(Config.cream, [(3, 4), (w * 0.35, 0), (w - 2, 3), (w, h * 0.5), (w - 4, h - 2),
                                   (w * 0.6, h), (2, h - 3), (0, h * 0.45)])
        }
    }

    static func button(_ w: Double, _ h: Double) -> SKTexture {
        make(w, h) { _ in polygon(Config.gold, [(0, 4), (w * 0.5, 0), (w - 3, 2), (w, h - 5), (w * 0.4, h), (4, h - 2)]) }
    }

    /// Аркуш для переходу між кімнатами, з рваними краями вгорі та внизу.
    static func sheet(_ w: Double, _ h: Double) -> SKTexture {
        make(w, h) { _ in
            let n = 16
            var pts: [(Double, Double)] = []
            for i in 0...n { pts.append((w * Double(i) / Double(n), i % 2 == 0 ? 2 : 18)) }
            for i in (0...n).reversed() { pts.append((w * Double(i) / Double(n), i % 2 == 0 ? h - 18 : h - 2)) }
            polygon(Config.cream, pts)
        }
    }

    static func icon(_ u: Upgrade) -> SKTexture {
        icons[u] ?? dot
    }

    private static let icons: [Upgrade: SKTexture] = Dictionary(uniqueKeysWithValues: Upgrade.allCases.map { u in
        (u, make(60, 60) { c in
            polygon(Config.gold, [(6, 6), (30, 1), (55, 5), (59, 31), (54, 55), (29, 59), (5, 54), (1, 29)])
            c.setStrokeColor(Config.back.cgColor)
            c.setLineWidth(6)
            c.setLineJoin(.round)
            c.setLineCap(.round)
            switch u {
            case .bounce:
                c.addLines(between: [CGPoint(x: 14, y: 18), CGPoint(x: 28, y: 44), CGPoint(x: 45, y: 17)])
                c.strokePath()
                c.addLines(between: [CGPoint(x: 33, y: 18), CGPoint(x: 45, y: 16), CGPoint(x: 47, y: 28)])
                c.strokePath()
            case .blast:
                polygon(Config.back, (0..<16).map { i in
                    let a = Double(i) / 16 * 2 * .pi
                    let r = i % 2 == 0 ? 21.0 : 10.0
                    return (30 + cos(a) * r, 30 + sin(a) * r)
                })
            case .life:
                heartShape(Config.back, 12, 14, 1.65)
            case .longer:
                for x in [16.0, 32.0] {
                    c.addLines(between: [CGPoint(x: x, y: 17), CGPoint(x: x + 13, y: 30), CGPoint(x: x, y: 43)])
                    c.strokePath()
                }
            case .bolt:
                polygon(Config.back, [(35, 8), (15, 34), (28, 34), (24, 52), (45, 25), (32, 25)])
            }
        })
    })

    // MARK: Інструменти

    private static func make(_ w: Double, _ h: Double, _ draw: (CGContext) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { draw($0.cgContext) }
        return SKTexture(image: image)
    }

    private static func fill(_ color: UIColor, _ build: (UIBezierPath) -> Void) {
        let path = UIBezierPath()
        build(path)
        path.close()
        color.setFill()
        path.fill()
    }

    private static func polygon(_ color: UIColor, _ pts: [(Double, Double)]) {
        fill(color) { p in
            for (i, q) in pts.enumerated() {
                let point = CGPoint(x: q.0, y: q.1)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
    }

    private static func circle(_ color: UIColor, _ x: Double, _ y: Double, _ r: Double) {
        color.setFill()
        UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    private static func heartShape(_ color: UIColor, _ x: Double, _ y: Double, _ k: Double) {
        polygon(color, [(11, 19), (1, 9), (1, 4), (5, 1), (9, 2), (11, 5), (13, 2), (17, 1), (21, 4), (21, 9)]
            .map { (x + $0.0 * k, y + $0.1 * k) })
    }
}

extension SKSpriteNode {
    /// Плоска тінь тієї ж форми.
    static func shadow(_ texture: SKTexture) -> SKSpriteNode {
        let s = SKSpriteNode(texture: texture)
        s.color = Config.shadow
        s.colorBlendFactor = 1
        s.alpha = Config.shadowAlpha
        s.position = Config.shadowOffset
        return s
    }
}

final class EnemyNode: SKNode {
    let kind: EnemyKind
    private let body: SKSpriteNode
    private let shade: SKSpriteNode
    private var pivots: [SKNode] = []
    private var pupils: [(SKSpriteNode, CGPoint)] = []

    init(kind: EnemyKind) {
        self.kind = kind
        let texture: SKTexture
        switch kind {
        case .chaser: texture = Art.chaser
        case .shooter: texture = Art.shooter
        case .shield: texture = Art.shieldman
        }
        body = SKSpriteNode(texture: texture)
        shade = .shadow(texture)
        super.init()
        zPosition = 20
        shade.zPosition = -3
        addChild(shade)
        addChild(body)
        for x in [-7.5, 7.5] {
            let eye = SKSpriteNode(texture: Art.eye)
            eye.position = CGPoint(x: x, y: 5)
            eye.zPosition = 1
            addChild(eye)
            let pupil = SKSpriteNode(texture: Art.pupil)
            pupil.zPosition = 2
            addChild(pupil)
            pupils.append((pupil, eye.position))
        }
        if kind == .shooter { addGear(Art.gun, x: 25, z: -1) }
        if kind == .shield { addGear(Art.plate, x: 24, z: 3) }
    }

    required init?(coder: NSCoder) { nil }

    private func addGear(_ texture: SKTexture, x: Double, z: Double) {
        let front = SKNode()
        let item = SKSpriteNode(texture: texture)
        item.position.x = x
        front.addChild(item)
        front.zPosition = z
        let back = SKNode()
        let dark = SKSpriteNode.shadow(texture)
        dark.position = CGPoint(x: x, y: 0)
        back.addChild(dark)
        back.position = Config.shadowOffset
        back.zPosition = -3
        addChild(front)
        addChild(back)
        pivots = [front, back]
    }

    func pose(_ e: Enemy, at p: Vec, hero: Vec, time: Double) {
        position = p.cg
        let look = (hero - p).unit * 2.6
        for (pupil, home) in pupils { pupil.position = CGPoint(x: home.x + look.x, y: home.y + look.y) }
        for pivot in pivots { pivot.zRotation = e.facing }
        let sway = kind == .chaser ? sin(time * 7 + p.x * 0.05) * 0.16 : sin(time * 3 + p.x * 0.05) * 0.05
        body.zRotation = sway
        shade.zRotation = sway
        let grown = min(1, max(0, 1 - e.spawn / Config.spawnTime))
        var size = grown + sin(grown * .pi) * 0.25
        if kind == .shooter && e.spawn <= 0 && e.reload < Config.shootWindup {
            size += 0.22 * (1 - e.reload / Config.shootWindup)
        }
        setScale(max(0.01, size))
    }
}

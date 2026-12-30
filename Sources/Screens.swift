import SpriteKit
import UIKit

/// Екран поверх гри: затемнення, написи та кнопки з обробкою дотиків.
final class Panel: SKNode {
    private struct Button { let frame: CGRect, node: SKNode, action: () -> Void }

    private let area: CGSize
    private var buttons: [Button] = []
    private var pressed: Int?
    private let age = CACurrentMediaTime()

    init(_ area: CGSize, dim: Double = 0.72) {
        self.area = area
        super.init()
        let cover = SKSpriteNode(color: Config.ink.withAlphaComponent(dim), size: CGSize(width: area.width + 80, height: area.height + 80))
        addChild(cover)
    }

    required init?(coder: NSCoder) { nil }

    var width: Double { min(350, Double(area.width) - 44) }

    @discardableResult
    func label(_ text: String, _ size: Double, _ color: UIColor, y: Double, x: Double = 0,
               align: SKLabelHorizontalAlignmentMode = .center, limit: Double? = nil) -> Caption {
        let l = Look.text(text, size, color)
        l.horizontalAlignmentMode = align
        l.position = CGPoint(x: x, y: y)
        l.zPosition = 2
        let room = limit ?? Double(area.width) - 40
        if Double(l.frame.width) > room { l.setScale(room / Double(l.frame.width)) }
        addChild(l)
        return l
    }

    /// Порожня кнопка; вміст додає той, хто викликав.
    @discardableResult
    func button(_ rect: CGRect, _ color: UIColor, action: @escaping () -> Void) -> SKNode {
        let node = SKNode()
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = 1
        node.addChild(Look.plate(rect.size, color))
        addChild(node)
        buttons.append(Button(frame: rect, node: node, action: action))
        return node
    }

    func button(_ text: String, y: Double, _ color: UIColor, height: Double = 62, action: @escaping () -> Void) {
        let node = button(CGRect(x: -width / 2, y: y - height / 2, width: width, height: height), color, action: action)
        node.addChild(Panel.caption(text, 21, .white, limit: width - 36))
    }

    static func caption(_ text: String, _ size: Double, _ color: UIColor, limit: Double) -> Caption {
        let l = Look.text(text, size, color)
        l.zPosition = 1
        if Double(l.frame.width) > limit { l.setScale(limit / Double(l.frame.width)) }
        return l
    }

    /// Картки підсилень вистрибують по черзі.
    func bounceIn() {
        for (i, b) in buttons.enumerated() {
            b.node.setScale(0.01)
            b.node.run(.sequence([.wait(forDuration: Double(i) * 0.07), .scale(to: 1.06, duration: 0.14), .scale(to: 1, duration: 0.07)]))
        }
    }

    // MARK: Дотики

    /// Перші миті не реагуємо, щоб випадковий тап із бою нічого не вибрав.
    func press(_ p: CGPoint, delay: Double = 0.3) {
        guard CACurrentMediaTime() - age > delay else { return }
        pressed = buttons.firstIndex { $0.frame.contains(p) }
        if let pressed { buttons[pressed].node.run(.scale(to: 0.94, duration: 0.05)) }
    }

    func release(_ p: CGPoint?) {
        guard let i = pressed else { return }
        pressed = nil
        buttons[i].node.run(.scale(to: 1, duration: 0.05))
        guard let p, buttons[i].frame.contains(p) else { return }
        Sound.shared.play(.click)
        buttons[i].action()
    }

    // MARK: Готові екрани

    static func menu(_ area: CGSize, play: @escaping () -> Void, levels: @escaping () -> Void,
                     endless: @escaping () -> Void, settings: @escaping () -> Void) -> Panel {
        let p = Panel(area, dim: 0.5), save = Save.shared
        p.label("РИКОШЕТ", 60, Config.pink, y: 230)
        p.label("НІЧНА ЗАЧИСТКА", 18, Config.cyan, y: 182)
        p.button(save.current > 1 ? "ПРОДОВЖИТИ: РІВЕНЬ \(save.current)" : "ПОЧАТИ КАМПАНІЮ", y: 100, Config.pink, height: 72, action: play)
        p.button("ВСІ РІВНІ", y: 18, Config.gold, action: levels)
        p.button(save.run.map { "НЕСКІНЧЕННИЙ: ПОВЕРХ \($0.depth)" } ?? "НЕСКІНЧЕННИЙ РЕЖИМ", y: -58, violet, action: endless)
        p.button("НАЛАШТУВАННЯ", y: -134, Config.cyan, action: settings)
        p.label("ПРОЙДЕНО \(save.times.count) З \(Campaign.count)", 15, Config.gold, y: -200)
        p.label("РЕКОРД НЕСКІНЧЕННОГО: \(save.bestDepth)   КОМБО ×\(Settings.bestCombo)", 13, .white, y: -226)
        return p
    }

    /// Одна сторінка: розділ і п'ять його рівнів.
    static func levels(_ area: CGSize, page: Int, turn: @escaping (Int) -> Void, pick: @escaping (Int) -> Void, back: @escaping () -> Void) -> Panel {
        let p = Panel(area, dim: 0.8), save = Save.shared
        let place = Place.allCases[page], first = page * Campaign.chapterSize + 1, last = Place.allCases.count - 1
        p.label("РОЗДІЛ \(page + 1)", 18, .white, y: 235)
        p.label(place.name, 42, Config.pink, y: 195)
        for i in 0..<Campaign.chapterSize {
            let level = first + i, boss = Campaign.isBoss(level), opened = level <= save.unlocked
            let y = 128 - Double(i) * 62
            let node = p.button(CGRect(x: -p.width / 2, y: y - 26, width: p.width, height: 52),
                                !opened ? UIColor(hex: 0x4A3A70) : boss ? Config.gold : Config.cyan) { if opened { pick(level) } }
            let left = caption(boss ? "\(level)  \(place.boss.name)" : "\(level)", 19, opened ? .white : .gray, limit: p.width - 130)
            left.horizontalAlignmentMode = .left
            left.position.x = -p.width / 2 + 20
            let right = caption(!opened ? "ЗАКРИТО" : save.times[level].map(clock) ?? "НОВИЙ", 14, opened ? Config.gold : .gray, limit: 90)
            right.horizontalAlignmentMode = .right
            right.position.x = p.width / 2 - 20
            node.addChild(left)
            node.addChild(right)
        }
        for (text, x, next) in [("‹", -p.width / 2, page - 1), ("›", p.width / 2 - 80, page + 1)] where next >= 0 && next <= last {
            p.button(CGRect(x: x, y: -236, width: 80, height: 58), violet) { turn(next) }.addChild(caption(text, 32, .white, limit: 60))
        }
        p.button(CGRect(x: -p.width / 2 + 92, y: -236, width: p.width - 184, height: 58), Config.cyan, action: back)
            .addChild(caption("НАЗАД", 19, .white, limit: p.width - 200))
        return p
    }

    static func endless(_ area: CGSize, run: Save.Run, resume: @escaping () -> Void, fresh: @escaping () -> Void, back: @escaping () -> Void) -> Panel {
        let p = Panel(area, dim: 0.8)
        p.label("НЕСКІНЧЕННИЙ", 38, violet, y: 190)
        p.label("ПОВЕРХ \(run.depth)   ЖИТТЯ \(run.lives)", 18, .white, y: 145)
        p.button("ПРОДОВЖИТИ", y: 70, Config.pink, action: resume)
        p.button("НОВИЙ ЗАБІГ", y: -12, Config.gold, action: fresh)
        p.button("НАЗАД", y: -94, Config.cyan, action: back)
        return p
    }

    private static let violet = UIColor(hex: 0xA06BFF)

    static func pause(_ area: CGSize, resume: @escaping () -> Void, restart: (() -> Void)?,
                      settings: @escaping () -> Void, quit: @escaping () -> Void) -> Panel {
        let p = Panel(area)
        p.label("ПАУЗА", 48, .white, y: 190)
        p.button("ПРОДОВЖИТИ", y: 90, Config.pink, action: resume)
        if let restart { p.button("РІВЕНЬ СПОЧАТКУ", y: 8, Config.gold, action: restart) }
        p.button("НАЛАШТУВАННЯ", y: -74, Config.cyan, action: settings)
        p.button("У МЕНЮ", y: -156, UIColor(hex: 0x8A5CFF), action: quit)
        return p
    }

    /// `reload` перемальовує екран після кожної зміни; `asking` означає підтвердження скидання.
    static func settings(_ area: CGSize, asking: Bool, reload: @escaping (Bool) -> Void, back: @escaping () -> Void) -> Panel {
        let p = Panel(area, dim: 0.86)
        p.label("НАЛАШТУВАННЯ", 32, .white, y: 230)
        func level(_ name: String, y: Double, _ value: Double, _ set: @escaping (Double) -> Void) {
            let half = p.width / 2
            p.label(name, 17, .white, y: y, x: -half, align: .left, limit: 110)
            for (sign, x) in [("−", half - 178), ("+", half - 48)] {
                let node = p.button(CGRect(x: x, y: y - 24, width: 48, height: 48), Config.cyan) {
                    let step = sign == "+" ? 0.2 : -0.2
                    set((min(1, max(0, value + step)) * 10).rounded() / 10)
                    Sound.shared.refresh()
                    reload(false)
                }
                node.addChild(caption(sign, 26, .white, limit: 40))
            }
            for i in 0..<5 {
                let on = value * 5 > Double(i) + 0.5
                let bar = SKSpriteNode(color: on ? Config.pink : UIColor(hex: 0x4A3A70), size: CGSize(width: 9, height: 26))
                bar.position = CGPoint(x: half - 117 + Double(i) * 14, y: y)
                bar.zPosition = 2
                p.addChild(bar)
            }
        }
        func toggle(_ name: String, y: Double, _ value: Bool, _ set: @escaping (Bool) -> Void) {
            p.button("\(name): \(value ? "ТАК" : "НІ")", y: y, value ? Config.pink : UIColor(hex: 0x5C4A8A), height: 54) {
                set(!value)
                reload(false)
            }
        }
        level("МУЗИКА", y: 160, Settings.music) { Settings.music = $0 }
        level("ЗВУКИ", y: 95, Settings.effects) { Settings.effects = $0 }
        toggle("ВІБРАЦІЯ", y: 25, Settings.vibration) { Settings.vibration = $0 }
        toggle("ТРЯСКА ЕКРАНА", y: -45, Settings.shaking) { Settings.shaking = $0 }
        p.button(asking ? "ТОЧНО СКИНУТИ?" : "СКИНУТИ ПРОГРЕС", y: -115, Config.gold, height: 54) {
            if asking { Settings.bestCombo = 0; Save.shared = Save() }
            reload(!asking)
        }
        p.button("НАЗАД", y: -200, Config.cyan, action: back)
        return p
    }

    static func upgrades(_ area: CGSize, _ offer: [Upgrade], note: String?, pick: @escaping (Upgrade) -> Void) -> Panel {
        let p = Panel(area)
        let w = p.width, h = 104.0
        p.label("ОБЕРИ ПІДСИЛЕННЯ", 25, .white, y: 212, limit: w)
        if let note { p.label(note, 13, Config.gold, y: 186, limit: w) }
        for (i, u) in offer.enumerated() {
            let color = [Config.pink, Config.cyan, Config.gold][i % 3]
            let node = p.button(CGRect(x: -w / 2, y: 112 - Double(i) * 122 - h / 2, width: w, height: h), color) { pick(u) }
            let icon = Look.symbol(u.info.symbol, 34, .white)
            icon.color = color
            icon.colorBlendFactor = 1
            icon.position.x = -w / 2 + 46
            icon.zPosition = 1
            node.addChild(icon)
            for (text, size, tint, y) in [(u.info.title, 19.0, color, 14.0), (u.info.note, 12.0, UIColor.white, -16.0)] {
                let l = caption(text, size, tint, limit: w - 104)
                l.horizontalAlignmentMode = .left
                l.position = CGPoint(x: -w / 2 + 88, y: y)
                node.addChild(l)
            }
        }
        p.bounceIn()
        return p
    }

    /// Підсумок: кінець кампанії або забігу.
    static func result(_ area: CGSize, _ title: [String], _ lines: [String],
                       again: (String, () -> Void)?, menu: @escaping () -> Void) -> Panel {
        let p = Panel(area)
        for (i, t) in title.enumerated() { p.label(t, 44, i == 0 ? Config.pink : Config.cyan, y: 200 - Double(i) * 50) }
        for (i, t) in lines.enumerated() { p.label(t, 18, i == 0 ? Config.gold : .white, y: 80 - Double(i) * 32) }
        if let again { p.button(again.0, y: -90, Config.pink, action: again.1) }
        p.button("У МЕНЮ", y: -170, Config.cyan, action: menu)
        return p
    }

    static func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
}

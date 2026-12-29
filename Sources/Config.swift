import UIKit

/// Увесь баланс і стиль гри в одному місці. Відстані в пунктах, час у секундах.
enum Config {
    // Симуляція
    static let step = 1.0 / 120.0
    static let maxFrame = 0.05

    // Приціл
    static let slowScale = 0.10
    static let slowDuration = 2.0
    static let minDrag = 22.0
    static let previewBounces = 2
    static let previewSpacing = 16.0
    static let inputBuffer = 0.25

    // Герой
    static let heroRadius = 16.0
    static let startLives = 3
    static let maxLives = 6
    static let dashSpeed = 1600.0
    static let dashLength = 1700.0
    static let dashBounces = 3
    static let dashReach = 5.0
    static let brakeDamping = 14.0
    static let brakeEndSpeed = 180.0
    static let hurtSafeTime = 1.3
    static let hurtPushRadius = 130.0
    static let hurtPushSpeed = 520.0

    // Підсилення
    static let upgradeEvery = 3
    static let longerDash = 1.3
    static let blastRadius = 80.0
    static let blastRadiusPerLevel = 25.0
    static let boltRange = 190.0

    // Вороги
    static let enemyRadius = 18.0
    static let spawnTime = 0.7
    static let spawnDistance = 230.0
    static let chaserSpeed = 78.0
    static let shooterSpeed = 52.0
    static let shieldSpeed = 50.0
    static let shieldTurn = 1.7
    static let shieldCover = 0.1
    static let shooterNear = 170.0
    static let shooterFar = 270.0
    static let shootEvery = 2.4
    static let shootWindup = 0.45
    static let bulletSpeed = 215.0
    static let bulletRadius = 6.0
    static let chaserPoints = 100
    static let shooterPoints = 150
    static let shieldPoints = 200

    // Кімнати
    static let shooterFromRoom = 2
    static let shieldFromRoom = 3
    static let blocksFromRoom = 4
    static let maxBlocks = 3
    static let blockSizes = [CGSize(width: 96, height: 44), CGSize(width: 48, height: 104), CGSize(width: 70, height: 70)]
    static let clearPause = 0.8
    static func enemyCount(room: Int) -> Int { min(12, 2 + Int((Double(room) * 0.85).rounded(.up))) }
    static func pace(room: Int) -> Double { min(1.9, 1 + Double(room - 1) * 0.045) }

    // Відчуття
    static let hitStop = 0.060
    static let stretch = 0.45
    static let trailTime = 0.24
    static let trailRadius = 11.0
    static let scrapsPerKill = 16
    static let shakeKill = 7.0
    static let shakeBounce = 3.0
    static let shakeHurt = 14.0

    // Стиль
    static let back = UIColor(hex: 0x14213D)
    static let cream = UIColor(hex: 0xFFF1D0)
    static let red = UIColor(hex: 0xFF5A5F)
    static let gold = UIColor(hex: 0xFFC93C)
    /// Тінь лише затемнює те, на що падає.
    static let shadow = UIColor(white: 0, alpha: 1)
    static let shadowAlpha = 0.38
    static let shadowOffset = CGPoint(x: 5, y: -6)
    static let font = "AvenirNext-Heavy"
    static let fontSmall = "AvenirNext-DemiBold"
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

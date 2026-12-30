import UIKit

/// Увесь баланс гри. Відстані в пунктах світу, час у секундах, кути в радіанах.
enum Config {
    static let step = 1.0 / 120.0
    static let maxFrame = 0.05
    static let tile = 44.0

    // Приціл і ривок
    static let slowScale = 0.10
    static let slowDuration = 2.0
    static let minDrag = 20.0
    static let fullDrag = 165.0
    static let previewBounces = 2
    static let previewSpacing = 15.0
    static let inputBuffer = 0.25
    static let heroRadius = 13.0
    static let dashSpeed = 1050.0
    static let dashShort = 90.0
    static let dashLong = 520.0
    static let dashBounces = 3
    static let dashReach = 6.0
    static let brakeDamping = 13.0
    static let brakeEndSpeed = 150.0

    // Енергія
    static let energy = 3
    static let energyTime = 1.5
    static let energyPerKill = 1.0
    static let hopSpeed = 620.0
    static let hopDamping = 6.0
    static let hopEndSpeed = 120.0

    // Стрільба
    static let magazine = 6
    static let ammoPerKill = 2
    static let shotSpeed = 760.0
    static let shotGap = 0.12
    static let aimAssist = 48.0
    static let autoAimRange = 440.0
    static let pickupMagnet = 80.0

    // Двері та шум
    static let doorStun = 2.2
    static let doorReach = 100.0
    static let doorPush = 300.0
    static let hearShot = 380.0
    static let hearCrash = 170.0

    // Вороги
    static let enemyRadius = 13.0
    static let sight = 270.0
    static let sightAngle = 0.62
    static let senseRadius = 42.0
    static let patrolSpeed = 46.0
    static let searchSpeed = 96.0
    static let rushSpeed = 168.0
    static let gunnerSpeed = 74.0
    static let turnSpeed = 7.0
    static let searchTime = 6.0
    static let forgetTime = 0.5
    static let shotWindup = 0.4
    static let batReach = 36.0
    static let batWindup = 0.24
    static let batRest = 0.6
    static let pistolRest = 0.85
    static let pistolRange = 235.0
    static let shotgunRest = 1.35
    static let shotgunRange = 150.0
    static let pellets = 5
    static let pelletSpread = 0.27
    static let pelletLife = 0.55
    static let enemyShotSpeed = 400.0

    static let threatPace = 0.35
    static let runnerSpeed = 225.0
    static let runnerWindup = 0.16
    static let shieldSpeed = 92.0
    static let shieldTurn = 2.3
    static let shieldCover = 0.15
    static let sniperRest = 1.5
    static let sniperRange = 420.0
    static let sniperWindup = 0.95
    static let sniperShotSpeed = 900.0
    static let sniperSight = 1.6
    static let barrelRadius = 100.0
    static let barrelHurtRadius = 78.0
    static let endlessLives = 3

    // Бос
    static let bossRingShots = 14
    static let bossRingSpeed = 250.0
    static let bossGuards = 4
    static let bossRadius = 21.0
    static let bossSpeed = 88.0
    static let bossShield = 0.45
    static let bossVolleys = 3
    static let bossVolleyGap = 0.22
    static let bossRest = 0.9
    static let bossCharge = 440.0
    static let bossChargeTime = 0.9
    static let bossDaze = 1.1

    // Підсилення
    static let longerDash = 1.3
    static let blastRadius = 85.0
    static let blastRadiusPerLevel = 25.0
    static let boltRange = 170.0
    static let extraMagazine = 3
    static let armorSafeTime = 1.2
    static let rechargeBoost = 0.35
    static let adrenalineCombo = 3
    static let rubberEnergy = 0.25
    static let twinSpread = 0.09
    static let quietHearing = 0.6
    static let extraSlow = 1.0
    static let shockRadius = 85.0
    static let shockStun = 0.9
    static let heavyDoor = 0.5
    static let lastRoundRadius = 95.0
    static let magnetBoost = 1.5
    static let ghostTime = 0.35
    static let reflexTime = 0.15
    static let camouflage = 0.8
    static let splinterRadius = 48.0
    static let longCombo = 0.6

    // Відчуття
    static let zoom = 1.15
    static let cameraEase = 6.5
    static let cameraLead = 70.0
    static let cameraMargin = 70.0
    static let cameraTilt = 0.045
    static let hitStop = 0.060
    static let stretch = 0.32
    static let comboTime = 2.6
    static let maxDecals = 150
    static let shakeKill = 6.0
    static let shakeShot = 3.5
    static let shakeCrash = 7.0
    static let shakeDeath = 15.0
    static let restartDelay = 0.75

    // Кольори інтерфейсу та ефектів
    static let pink = UIColor(hex: 0xFF2FA0)
    static let cyan = UIColor(hex: 0x28E6FF)
    static let gold = UIColor(hex: 0xFFD23C)
    static let ink = UIColor(hex: 0x160A30)
    static let blood = UIColor(hex: 0xD3123F)
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

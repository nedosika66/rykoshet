import AVFoundation
import UIKit

/// Налаштування та рекорди гравця.
enum Settings {
    private static let store = UserDefaults.standard

    private static func number(_ key: String, _ fallback: Double) -> Double { store.object(forKey: key) as? Double ?? fallback }
    private static func flag(_ key: String) -> Bool { store.object(forKey: key) as? Bool ?? true }

    static var music: Double {
        get { number("music", 0.6) }
        set { store.set(newValue, forKey: "music") }
    }
    static var effects: Double {
        get { number("effects", 0.8) }
        set { store.set(newValue, forKey: "effects") }
    }
    static var vibration: Bool {
        get { flag("vibration") }
        set { store.set(newValue, forKey: "vibration") }
    }
    static var shaking: Bool {
        get { flag("shaking") }
        set { store.set(newValue, forKey: "shaking") }
    }
    /// Найшвидше проходження в секундах, 0, якщо його ще не було.
    static var bestTime: Double {
        get { number("bestTime", 0) }
        set { store.set(newValue, forKey: "bestTime") }
    }
    static var bestCombo: Int {
        get { store.integer(forKey: "bestCombo") }
        set { store.set(newValue, forKey: "bestCombo") }
    }
    static func resetRecords() {
        store.removeObject(forKey: "bestTime")
        store.removeObject(forKey: "bestCombo")
    }
}

enum Effect: String, CaseIterable {
    case shot, shotEnemy = "shot_enemy", shotgun, empty, dash, bounce, door, glass, kill, bossHit = "boss_hit"
    case death, pickup, upgrade, clear, click, noEnergy = "no_energy"
}

/// Музика й короткі звуки. Чужу музику не перебиває: поки вона грає, своя мовчить.
final class Sound {
    static let shared = Sound()

    private final class Pool {
        var players: [AVAudioPlayer] = []
        var next = 0
        var last = 0.0
    }

    private let queue = DispatchQueue(label: "rykoshet.sound", qos: .userInitiated)
    private var pools: [Effect: Pool] = [:]
    private var track: AVAudioPlayer?
    private var trackName = ""
    private var quiet = false

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        queue.async { [self] in
            for effect in Effect.allCases {
                guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav") else { continue }
                let pool = Pool()
                pool.players = (0..<3).compactMap { _ in try? AVAudioPlayer(contentsOf: url) }
                pool.players.forEach { $0.prepareToPlay() }
                pools[effect] = pool
            }
        }
        let center = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, AVAudioSession.silenceSecondaryAudioHintNotification,
                     AVAudioSession.interruptionNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        }
    }

    func play(_ effect: Effect, _ volume: Double = 1) {
        let level = Float(volume * Settings.effects)
        guard level > 0 else { return }
        queue.async { [self] in
            guard let pool = pools[effect], !pool.players.isEmpty else { return }
            let now = CACurrentMediaTime()
            guard now - pool.last > 0.03 else { return }
            pool.last = now
            let player = pool.players[pool.next]
            pool.next = (pool.next + 1) % pool.players.count
            player.currentTime = 0
            player.volume = level
            player.play()
        }
    }

    func music(_ name: String) {
        guard name != trackName else { return refresh() }
        trackName = name
        if let old = track {
            old.setVolume(0, fadeDuration: 0.5)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { old.stop() }
        }
        track = Bundle.main.url(forResource: "music_" + name, withExtension: "m4a").flatMap { try? AVAudioPlayer(contentsOf: $0) }
        track?.numberOfLoops = -1
        track?.volume = 0
        refresh()
    }

    /// Тихіше на паузі.
    func duck(_ on: Bool) {
        quiet = on
        refresh()
    }

    func refresh() {
        guard let track else { return }
        if Settings.music <= 0 || AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint {
            track.pause()
            return
        }
        if !track.isPlaying { track.play() }
        track.setVolume(Float(Settings.music * (quiet ? 0.35 : 1)), fadeDuration: 0.4)
    }
}

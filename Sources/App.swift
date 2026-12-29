import AVFoundation
import SpriteKit
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Гра беззвучна: ambient гарантує, що чужа музика грає далі.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        return true
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.backgroundColor = Config.back
        window.rootViewController = GameController()
        window.makeKeyAndVisible()
        self.window = window
    }
}

final class GameController: UIViewController {
    private let skView = SKView()
    private var game: GameScene?

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func loadView() {
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 120
        skView.backgroundColor = Config.back
        view = skView
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        refresh()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        refresh()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refresh()
    }

    private func refresh() {
        guard view.window != nil, view.bounds.width > 0, view.bounds.height > view.bounds.width else { return }
        if let game {
            game.relayout(size: view.bounds.size, insets: view.safeAreaInsets)
        } else {
            let scene = GameScene(size: view.bounds.size)
            scene.insets = view.safeAreaInsets
            scene.scaleMode = .resizeFill
            game = scene
            skView.presentScene(scene)
        }
    }
}

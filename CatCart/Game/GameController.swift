import SpriteKit
import SwiftUI

// Holds the one SpriteKit view (scenery, board, HUD) and the cat's SceneKit
// view on top of it, and moves between the home screen, playing, and the
// cards that pop up (pause, win, out of moves, settings).

final class GameController: ObservableObject, BoardSceneDelegate {
    enum Screen { case home, playing }
    enum Overlay: Equatable {
        case none
        case pause
        case win(level: Int, stars: Int, score: Int)
        case outOfMoves
        case settings
    }

    @Published var screen: Screen = .home
    @Published var overlay: Overlay = .none
    /// Goals still open, for the out-of-moves card.
    @Published var openGoals: [(GoalKind, Int)] = []

    let skView = SKView()
    let scene: BoardScene
    let cat = CatStage()
    lazy var host = GameHostView(controller: self)

    private(set) var catRect = CGRect.zero
    private(set) var homeCatRect = CGRect.zero
    /// Where the cat should be: on the home screen, beside the board, or big
    /// and centered to celebrate.
    enum CatSpot { case home, stage, showcase }
    private(set) var catSpot: CatSpot = .home

    init() {
        scene = BoardScene(size: CGSize(width: 390, height: 844))
        scene.host = self
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 60
        skView.presentScene(scene)
        Sound.shared.start()
        scene.showSeason(Level.make(Store.shared.level).season)
        // Testing and screenshots: CATCART_PLAY=1 skips the home screen.
        if Dev.flag("CATCART_PLAY") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.play() }
        }
    }

    // MARK: - Flow

    func play() {
        overlay = .none
        screen = .playing
        Sound.shared.tap()
        scene.start(level: Store.shared.level)
        moveCat(.stage)
    }

    func replay() {
        overlay = .none
        scene.isPaused = false
        scene.start(level: scene.level.number)
        moveCat(.stage)
    }

    func next() {
        play()
    }

    func home() {
        overlay = .none
        scene.endCelebration()
        scene.isPaused = false
        screen = .home
        scene.setPlaying(false, animated: true)
        scene.showSeason(Level.make(Store.shared.level).season)
        moveCat(.home)
    }

    func resume() {
        overlay = .none
        scene.isPaused = false
    }

    func moreMoves() {
        overlay = .none
        moveCat(.stage)
        scene.addMoves(5)
    }

    func openSettings() { overlay = .settings }

    func closeSettings() {
        scene.refreshLanguage()
        overlay = screen == .playing ? .pause : .none
    }

    func pickCat(_ step: Int) {
        let all = CatChoice.allCases
        let i = all.firstIndex(of: Store.shared.cat)!
        let next = all[(i + step + all.count) % all.count]
        Store.shared.cat = next
        cat.setCat(next)
        cat.send(.cheer(1))
        Sound.shared.note(8 + i % 5)
        Sound.shared.say(next.name)
    }

    func moveCat(_ spot: CatSpot) {
        catSpot = spot
        cat.frame(close: spot == .stage)
        UIView.animate(withDuration: 0.55, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2) {
            self.host.layoutCat()
        }
    }

    // MARK: - Scene callbacks

    func sceneLayout(catRect: CGRect, homeCatRect: CGRect) {
        self.catRect = catRect
        self.homeCatRect = homeCatRect
        host.layoutCat()
    }

    func sceneWon(level: Int, stars: Int, score: Int) {
        Store.shared.finished(level: level, stars: stars)
        moveCat(.showcase)
        cat.send(.celebrate)
        let r = host.showcaseRect
        scene.celebrate(around: CGPoint(x: r.midX, y: r.midY))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            overlay = .win(level: level, stars: stars, score: score)
        }
    }

    func sceneOutOfMoves() {
        openGoals = scene.openGoals
        Sound.shared.say(tr("步数用完了，还差一点点！", "步數用完了，還差一點點！", "Out of moves. So close!"))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { overlay = .outOfMoves }
    }

    func scenePause() {
        scene.isPaused = true
        withAnimation(.easeOut(duration: 0.2)) { overlay = .pause }
    }

    func catSend(_ e: CatStage.Event) { cat.send(e) }
}

/// The UIKit view that holds both renderers.
final class GameHostView: UIView {
    unowned let controller: GameController

    init(controller: GameController) {
        self.controller = controller
        super.init(frame: .zero)
        addSubview(controller.skView)
        addSubview(controller.cat.view)
        backgroundColor = UIColor(hex: 0xFFF4EC)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        controller.skView.frame = bounds
        controller.scene.size = bounds.size
        controller.scene.setSafeArea(top: safeAreaInsets.top, bottom: safeAreaInsets.bottom)
        layoutCat()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    func layoutCat() {
        let v = controller.cat.view
        switch controller.catSpot {
        case .home: v.frame = controller.homeCatRect
        case .stage: v.frame = controller.catRect
        case .showcase: v.frame = showcaseRect
        }
    }

    /// Big and centered above the win card.
    var showcaseRect: CGRect {
        let s = min(bounds.width * 0.85, bounds.height * 0.4)
        return CGRect(x: (bounds.width - s) / 2, y: safeAreaInsets.top + 20, width: s, height: s)
    }
}

struct GameHost: UIViewRepresentable {
    let controller: GameController
    func makeUIView(context: Context) -> GameHostView { controller.host }
    func updateUIView(_ uiView: GameHostView, context: Context) {}
}

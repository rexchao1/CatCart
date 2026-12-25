import SpriteKit
import UIKit

// The play screen, drawn in SpriteKit: the painted season, the top bar, the
// goal card beside the cat, the board, and every animation. The puzzle rules
// live in Board; this file only shows them and takes touches.
//
// Pace is deliberately unhurried (see docs/prd.md): nothing on this screen is
// timed, and every animation is slow enough to follow.

protocol BoardSceneDelegate: AnyObject {
    func sceneLayout(catRect: CGRect, homeCatRect: CGRect)
    func sceneWon(level: Int, stars: Int, score: Int)
    func sceneOutOfMoves()
    func scenePause()
    func catSend(_ e: CatStage.Event)
}

final class BoardScene: SKScene {
    weak var host: BoardSceneDelegate?
    static let autoplay = Dev.flag("CATCART_AUTOPLAY")

    // Layout, in scene points (origin bottom-left).
    private var safeTop: CGFloat = 0
    private var safeBottom: CGFloat = 0
    private var tile: CGFloat = 60
    private var boardRect = CGRect.zero
    private var boardPad: CGFloat = 0
    private var stageRect = CGRect.zero

    // Layers.
    private let backdrop = SKSpriteNode()
    private var particles: SKEmitterNode?
    private let hud = SKNode()
    private let boardNode = SKNode()
    private let tray = SKSpriteNode()
    private let crop = SKCropNode()
    private let iceLayer = SKNode()
    private let pieceLayer = SKNode()
    private let fx = SKNode()
    private let selectRing = SKShapeNode()
    private let hintPaw = SKSpriteNode()

    // HUD parts.
    private let pauseButton = SKSpriteNode()
    private let titleLabel = SKSpriteNode()
    private let movesBadge = SKSpriteNode()
    private let movesLabel = SKSpriteNode()
    private let movesCaption = SKSpriteNode()
    private let goalCard = SKSpriteNode()
    private var goalRows: [(kind: GoalKind, icon: SKSpriteNode, label: SKSpriteNode, check: SKSpriteNode)] = []
    private let bottomBar = SKNode()
    private let hintButton = SKSpriteNode()
    private var tipNode: SKSpriteNode?
    private let scoreLabel = SKSpriteNode()

    // Game state.
    private(set) var level = Level.make(1)
    private var board: Board?
    private var sprites: [Int: SKSpriteNode] = [:]
    private var iceSprites: [Pos: SKSpriteNode] = [:]
    private var goalsLeft: [GoalKind: Int] = [:]
    private var shownLeft: [GoalKind: Int] = [:]
    private(set) var movesLeft = 0
    private var score = 0
    private var usedExtra = false
    private var busy = true
    private var selected: Pos?
    private var touchStart: Pos?
    private var touchPoint = CGPoint.zero
    private var swiped = false
    private var idle: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var hinting = false
    private var playing = false
    private var movesMade = 0
    private var currentSeason: Season?

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = UIColor(hex: 0xFFF4EC)
        backdrop.anchorPoint = .zero
        backdrop.zPosition = -100
        addChild(backdrop)
        hud.zPosition = 10
        addChild(hud)
        boardNode.zPosition = 5
        addChild(boardNode)
        boardNode.addChild(tray)
        crop.zPosition = 1
        boardNode.addChild(crop)
        let content = SKNode()
        crop.addChild(content)
        content.addChild(iceLayer)
        pieceLayer.zPosition = 2
        content.addChild(pieceLayer)
        selectRing.zPosition = 1
        selectRing.isHidden = true
        content.addChild(selectRing)
        fx.zPosition = 20
        addChild(fx)
        hintPaw.zPosition = 30
        hintPaw.isHidden = true
        addChild(hintPaw)

        hud.addChild(pauseButton)
        hud.addChild(titleLabel)
        hud.addChild(movesBadge)
        movesBadge.addChild(movesLabel)
        movesBadge.addChild(movesCaption)
        hud.addChild(goalCard)
        hud.addChild(bottomBar)
        bottomBar.addChild(hintButton)
        bottomBar.addChild(scoreLabel)
        movesLabel.zPosition = 1
        movesCaption.zPosition = 1
        setPlaying(false, animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Layout

    func setSafeArea(top: CGFloat, bottom: CGFloat) {
        safeTop = top
        safeBottom = bottom
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layout()
    }

    private func layout() {
        guard size.width > 50, size.height > 50 else { return }
        let W = size.width, H = size.height
        let topBarH: CGFloat = 70
        let bottomH: CGFloat = 78
        let sideMargin: CGFloat = 10
        let avail = H - safeTop - topBarH - bottomH - safeBottom
        let minStage: CGFloat = 165
        let byWidth = (W - sideMargin * 2) / (CGFloat(level.cols) + 0.32)
        let byHeight = (avail - minStage) / (CGFloat(level.rows) + 0.32)
        tile = floor(min(byWidth, byHeight, 80))
        boardPad = tile * 0.16
        let bw = CGFloat(level.cols) * tile + boardPad * 2
        let bh = CGFloat(level.rows) * tile + boardPad * 2
        boardRect = CGRect(x: (W - bw) / 2, y: safeBottom + bottomH, width: bw, height: bh)
        let stageTop = H - safeTop - topBarH
        stageRect = CGRect(x: 0, y: boardRect.maxY + 4, width: W, height: max(0, stageTop - boardRect.maxY - 4))

        // Backdrop and particles for the season.
        if currentSeason != level.season || backdrop.size != size {
            currentSeason = level.season
            let img = Backdrop.image(level.season, size: size)
            backdrop.texture = SKTexture(image: img)
            backdrop.size = size
            particles?.removeFromParent()
            let p = Backdrop.particles(level.season, size: size)
            p.zPosition = -50
            addChild(p)
            particles = p
        }

        // Board tray and crop.
        tray.texture = SKTexture(image: PieceArt.boardImage(cols: level.cols, rows: level.rows, tile: tile))
        tray.size = boardRect.size
        tray.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
        let mask = SKSpriteNode(color: .white, size: CGSize(width: CGFloat(level.cols) * tile, height: CGFloat(level.rows) * tile))
        mask.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
        crop.maskNode = mask

        // Top bar.
        let barY = H - safeTop - topBarH / 2
        pauseButton.texture = Self.pauseTexture()
        pauseButton.size = CGSize(width: 60, height: 60)
        pauseButton.position = CGPoint(x: 16 + 30, y: barY)
        titleLabel.position = CGPoint(x: W / 2, y: barY)
        movesBadge.texture = Self.movesTexture()
        movesBadge.size = CGSize(width: 104, height: 84)
        movesBadge.position = CGPoint(x: W - 16 - 48, y: barY)
        movesCaption.position = CGPoint(x: 0, y: 15)
        movesLabel.position = CGPoint(x: 0, y: -9)

        // Goal card on the right of the stage; the cat takes the left.
        layoutGoalCard()

        // Bottom bar: tip or score on the left, the hint button on the right.
        let bottomY = safeBottom + bottomH / 2 - 2
        hintButton.texture = Self.hintTexture()
        hintButton.size = CGSize(width: 128, height: 60)
        hintButton.position = CGPoint(x: W - 16 - 64, y: bottomY)
        scoreLabel.position = CGPoint(x: 24, y: bottomY)
        scoreLabel.anchorPoint = CGPoint(x: 0, y: 0.5)
        tipNode?.position = CGPoint(x: 18, y: bottomY)

        // Pieces.
        if let board {
            for p in board.allPositions {
                if let piece = board[p], let s = sprites[piece.id] {
                    s.position = point(p)
                    s.size = pieceSize
                    s.texture = PieceArt.texture(for: piece.kind, size: tile)
                }
                if let ice = iceSprites[p] {
                    ice.position = point(p)
                    ice.size = CGSize(width: tile, height: tile)
                }
            }
        }

        let catW = min(W * 0.55, stageRect.height * 1.25)
        let catRect = CGRect(x: max(0, W * 0.27 - catW / 2), y: stageRect.minY, width: catW, height: stageRect.height + 10)
        let homeSize = min(W * 0.95, H * 0.42)
        let homeRect = CGRect(x: (W - homeSize) / 2, y: H * 0.28, width: homeSize, height: homeSize)
        host?.sceneLayout(catRect: uiRect(catRect), homeCatRect: uiRect(homeRect))
    }

    /// Scene rect (y up) to UIKit rect (y down).
    private func uiRect(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: size.height - r.maxY, width: r.width, height: r.height)
    }

    private var pieceSize: CGSize { CGSize(width: tile * 0.98, height: tile * 0.98) }

    private func point(_ p: Pos) -> CGPoint {
        CGPoint(x: boardRect.minX + boardPad + (CGFloat(p.c) + 0.5) * tile,
                y: boardRect.minY + boardPad + (CGFloat(p.r) + 0.5) * tile)
    }

    private func cell(at pt: CGPoint) -> Pos? {
        let c = Int(floor((pt.x - boardRect.minX - boardPad) / tile))
        let r = Int(floor((pt.y - boardRect.minY - boardPad) / tile))
        let p = Pos(c: c, r: r)
        return board?.inBounds(p) == true ? p : nil
    }

    private func layoutGoalCard() {
        let W = size.width
        let cardW = min(W * 0.44, 200)
        let rowsN = max(1, level.goals.count)
        let rowH: CGFloat = min(54, (stageRect.height - 56) / CGFloat(rowsN))
        let cardH = 44 + rowH * CGFloat(rowsN) + 8
        goalCard.texture = Self.goalCardTexture(size: CGSize(width: cardW, height: cardH))
        goalCard.size = CGSize(width: cardW + 20, height: cardH + 20)
        goalCard.position = CGPoint(x: W - 14 - cardW / 2, y: stageRect.midY + 2)
        goalCard.childNode(withName: "header")?.removeFromParent()
        let header = Label.node(tr("目标", "目標", "Goal"), size: 22, color: .white)
        header.name = "header"
        header.position = CGPoint(x: 0, y: cardH / 2 - 21)
        header.zPosition = 1
        goalCard.addChild(header)
        for (i, row) in goalRows.enumerated() {
            let y = cardH / 2 - 44 - rowH * (CGFloat(i) + 0.5) - 2
            let iconSize = min(rowH - 4, 50)
            row.icon.size = CGSize(width: iconSize, height: iconSize)
            row.icon.position = CGPoint(x: -cardW / 2 + 14 + iconSize / 2, y: y)
            row.label.position = CGPoint(x: -cardW / 2 + 22 + iconSize, y: y)
            row.check.position = CGPoint(x: cardW / 2 - 30, y: y)
        }
    }

    // MARK: - Starting

    func setPlaying(_ on: Bool, animated: Bool) {
        playing = on
        let a: CGFloat = on ? 1 : 0
        for n in [hud, boardNode] as [SKNode] {
            n.removeAction(forKey: "fade")
            if animated { n.run(.fadeAlpha(to: a, duration: 0.35), withKey: "fade") } else { n.alpha = a }
        }
        hintPaw.isHidden = true
        if !on { busy = true }
    }

    func showSeason(_ s: Season) {
        // The home screen shows the season of the next level.
        level = Level.make(Store.shared.level)
        layout()
    }

    func start(level n: Int) {
        removeAction(forKey: "flow")
        fx.removeAllChildren()
        party.removeAllChildren()
        party.removeFromParent()
        level = Level.make(n)
        let b = Board(level: level)
        board = b
        movesLeft = Dev.number("CATCART_MOVES") ?? level.moves
        score = 0
        movesMade = 0
        usedExtra = false
        selected = nil
        selectRing.isHidden = true
        goalsLeft = [:]
        for (k, v) in level.goals { goalsLeft[k] = v }
        shownLeft = goalsLeft
        pieceLayer.removeAllChildren()
        iceLayer.removeAllChildren()
        sprites = [:]
        iceSprites = [:]

        // HUD texts.
        Label.set(titleLabel, tr("第 \(n) 关", "第 \(n) 關", "Level \(n)"), size: 30, color: UIColor(hex: 0x6B3A1F), stroke: .white, strokeWidth: 0.22)
        Label.set(movesCaption, tr("步数", "步數", "Moves"), size: 14, color: UIColor(hex: 0xFFE7A8))
        updateMoves(bounce: false)
        updateScore()
        goalRows.forEach { $0.icon.removeFromParent(); $0.label.removeFromParent(); $0.check.removeFromParent() }
        goalRows = []
        for (k, _) in level.goals {
            let icon = SKSpriteNode(texture: goalIcon(k))
            let label = SKSpriteNode()
            label.anchorPoint = CGPoint(x: 0, y: 0.5)
            let check = Label.node("✓", size: 34, color: UIColor(hex: 0x2EAF4F), stroke: .white, strokeWidth: 0.2)
            check.isHidden = true
            for n in [icon, label, check] { n.zPosition = 1; goalCard.addChild(n) }
            goalRows.append((k, icon, label, check))
        }
        for row in goalRows { updateGoal(row.kind, bounce: false) }

        // Tip for teaching levels, else the score.
        tipNode?.removeFromParent()
        tipNode = nil
        if let tip = level.tip {
            let t = Label.wrapped(tipText(tip), size: 19, color: UIColor(hex: 0x5A3418), width: size.width - 170)
            t.anchorPoint = CGPoint(x: 0, y: 0.5)
            bottomBar.addChild(t)
            tipNode = t
            scoreLabel.isHidden = true
        } else {
            scoreLabel.isHidden = false
        }

        layout()

        // Ice first, then pieces dropping in column by column.
        for p in b.allPositions where b.ice[p.c][p.r] > 0 {
            let s = SKSpriteNode(texture: PieceArt.iceTexture(layers: b.ice[p.c][p.r], size: tile))
            s.size = CGSize(width: tile, height: tile)
            s.position = point(p)
            iceLayer.addChild(s)
            iceSprites[p] = s
        }
        for p in b.allPositions {
            guard let piece = b[p] else { continue }
            let s = makeSprite(piece)
            let end = point(p)
            s.position = CGPoint(x: end.x, y: end.y + boardRect.height)
            let delay = Double(p.c) * 0.04 + Double(p.r) * 0.03
            s.run(.sequence([.wait(forDuration: delay), drop(to: end, distance: boardRect.height)]))
        }
        busy = true
        idle = 0
        setPlaying(true, animated: true)
        run(.wait(forDuration: 0.9)) { [weak self] in self?.introduce() }
    }

    private func introduce() {
        // Say the goal out loud and show it over the board.
        var parts: [String] = []
        for (k, v) in level.goals {
            switch k {
            case let .gem(g): parts.append(tr("\(v)个\(g.name)", "\(v)個\(g.name)", "\(v) \(g.name)"))
            case .ice: parts.append(tr("\(v)块冰", "\(v)塊冰", "\(v) ice"))
            case .box: parts.append(tr("\(v)个纸箱", "\(v)個紙箱", "\(v) boxes"))
            }
        }
        let goalText = parts.joined(separator: tr("和", "和", " and "))
        let verb: String
        if level.goals.allSatisfy({ if case .gem = $0.0 { return true }; return false }) {
            verb = tr("收集", "收集", "Collect ")
        } else {
            verb = tr("消除", "消除", "Clear ")
        }
        Sound.shared.say(tr("第\(level.number)关。\(verb)\(goalText)", "第\(level.number)關。\(verb)\(goalText)", "Level \(level.number). \(verb)\(goalText)"))
        banner(tr("第 \(level.number) 关", "第 \(level.number) 關", "Level \(level.number)"), sub: verb + goalText, hold: 1.8)
        run(.wait(forDuration: 1.2)) { [weak self] in
            guard let self else { return }
            self.busy = false
            self.idle = self.level.number == 1 ? 6 : 0
        }
    }

    var openGoals: [(GoalKind, Int)] {
        level.goals.compactMap { k, _ in
            let left = goalsLeft[k] ?? 0
            return left > 0 ? (k, left) : nil
        }
    }

    /// Redraws every text after the language changes.
    func refreshLanguage() {
        if board != nil {
            Label.set(titleLabel, tr("第 \(level.number) 关", "第 \(level.number) 關", "Level \(level.number)"), size: 30, color: UIColor(hex: 0x6B3A1F), stroke: .white, strokeWidth: 0.22)
            Label.set(movesCaption, tr("步数", "步數", "Moves"), size: 14, color: UIColor(hex: 0xFFE7A8))
            updateScore()
            if let old = tipNode, let tip = level.tip {
                let t = Label.wrapped(tipText(tip), size: 19, color: UIColor(hex: 0x5A3418), width: size.width - 170)
                t.anchorPoint = CGPoint(x: 0, y: 0.5)
                bottomBar.addChild(t)
                old.removeFromParent()
                tipNode = t
            }
        }
        currentSeason = nil
        layout()
    }

    func addMoves(_ n: Int) {
        movesLeft += n
        usedExtra = true
        updateMoves(bounce: true)
        busy = false
        idle = 0
        Sound.shared.gentleChord()
        Sound.shared.say(tr("再给你\(n)步，加油！", "再給你\(n)步，加油！", "\(n) more moves. You can do it!"))
    }

    // MARK: - Sprites

    private func makeSprite(_ piece: Piece) -> SKSpriteNode {
        let s = SKSpriteNode(texture: PieceArt.texture(for: piece.kind, size: tile))
        s.size = pieceSize
        pieceLayer.addChild(s)
        sprites[piece.id] = s
        decorate(s, piece.kind)
        return s
    }

    /// Powered pieces breathe, so they stand out on the board.
    private func decorate(_ s: SKSpriteNode, _ kind: Kind) {
        s.removeAction(forKey: "alive")
        s.setScale(1)
        guard kind.isPowered else { return }
        let pulse = SKAction.sequence([.scale(to: 1.08, duration: 0.6), .scale(to: 0.96, duration: 0.6)])
        pulse.timingMode = .easeInEaseOut
        if kind == .rainbow {
            s.run(.repeatForever(.group([pulse, .rotate(byAngle: -.pi * 2, duration: 6)])), withKey: "alive")
        } else {
            s.run(.repeatForever(pulse), withKey: "alive")
        }
    }

    private func drop(to end: CGPoint, distance: CGFloat) -> SKAction {
        let t = 0.22 + 0.14 * Double(min(1, distance / max(1, boardRect.height)))
        let fall = SKAction.move(to: end, duration: t)
        fall.timingMode = .easeIn
        let squash = SKAction.sequence([
            .group([.scaleX(to: 1.1, y: 0.88, duration: 0.07), .moveBy(x: 0, y: -tile * 0.04, duration: 0.07)]),
            .group([.scaleX(to: 1, y: 1, duration: 0.12), .moveBy(x: 0, y: tile * 0.04, duration: 0.12)]),
        ])
        return .sequence([fall, squash])
    }

    private func goalIcon(_ k: GoalKind) -> SKTexture {
        SKTexture(image: PieceArt.goalImage(k, size: 60))
    }

    // MARK: - HUD updates

    private func updateMoves(bounce: Bool) {
        let low = movesLeft <= 3
        Label.set(movesLabel, "\(movesLeft)", size: 32, color: low ? UIColor(hex: 0xFFF07A) : .white)
        if bounce {
            movesBadge.run(.sequence([.scale(to: 1.15, duration: 0.08), .scale(to: 1, duration: 0.15)]))
        }
    }

    private func updateScore() {
        Label.set(scoreLabel, tr("得分 \(score)", "得分 \(score)", "Score \(score)"), size: 22, color: UIColor(hex: 0x6B3A1F), stroke: .white, strokeWidth: 0.18)
    }

    private func updateGoal(_ k: GoalKind, bounce: Bool) {
        guard let row = goalRows.first(where: { $0.kind == k }) else { return }
        let left = shownLeft[k] ?? 0
        if left <= 0 {
            row.label.isHidden = true
            if row.check.isHidden {
                row.check.isHidden = false
                row.check.setScale(0.2)
                row.check.run(.sequence([.scale(to: 1.3, duration: 0.15), .scale(to: 1, duration: 0.1)]))
            }
        } else {
            row.label.isHidden = false
            Label.set(row.label, "\(left)", size: 32, color: UIColor(hex: 0x5A3418))
        }
        if bounce {
            row.icon.run(.sequence([.scale(to: 1.25, duration: 0.07), .scale(to: 1, duration: 0.12)]))
        }
    }

    private func tipText(_ t: Tip) -> String {
        switch t {
        case .firstMatch: return tr("点一个，再点它旁边的，换位置。三个一样的连成一排就消掉！",
                                    "點一個，再點它旁邊的，換位置。三個一樣的連成一排就消掉！",
                                    "Tap one, then the one next to it, to swap. Line up three the same!")
        case .four: return tr("四个连成一排，会变出条纹宝贝，能消掉一整行！",
                              "四個連成一排，會變出條紋寶貝，能消掉一整行！",
                              "Match four to make a striped piece. It clears a whole line!")
        case .five: return tr("五个连成一排，会变出彩虹猫爪球！",
                              "五個連成一排，會變出彩虹貓爪球！",
                              "Match five to make a rainbow paw ball!")
        case .ice: return tr("在冰块上消除，冰就会碎掉。",
                             "在冰塊上消除，冰就會碎掉。",
                             "Match on top of the ice to break it.")
        case .boxes: return tr("在纸箱旁边消除，纸箱就会打开。",
                               "在紙箱旁邊消除，紙箱就會打開。",
                               "Match next to a box to open it.")
        }
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, playing else { return }
        let pt = scenePoint(t)
        idle = 0
        clearHint()
        if pauseButton.contains(pt) {
            press(pauseButton) { [weak self] in self?.host?.scenePause() }
            return
        }
        if hintButton.contains(pt) {
            press(hintButton) { [weak self] in self?.showHint(spoken: true) }
            return
        }
        guard !busy, let p = cell(at: pt) else { touchStart = nil; return }
        touchStart = p
        touchPoint = pt
        swiped = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let start = touchStart, !swiped, !busy else { return }
        let pt = scenePoint(t)
        let dx = pt.x - touchPoint.x, dy = pt.y - touchPoint.y
        guard max(abs(dx), abs(dy)) > tile * 0.38 else { return }
        swiped = true
        let target = abs(dx) > abs(dy) ? Pos(c: start.c + (dx > 0 ? 1 : -1), r: start.r)
                                        : Pos(c: start.c, r: start.r + (dy > 0 ? 1 : -1))
        deselect()
        attempt(start, target)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { touchStart = nil }
        guard let start = touchStart, !swiped, !busy else { return }
        if let s = selected {
            if s == start {
                deselect()
            } else if s.adjacent(start) {
                deselect()
                attempt(s, start)
            } else {
                select(start)
            }
        } else {
            select(start)
        }
    }

    /// Where a touch is, in scene points. Worked out from the view, because
    /// UITouch.location(in: node) came back upside down inside this view stack.
    private func scenePoint(_ t: UITouch) -> CGPoint {
        guard let v = view else { return t.location(in: self) }
        let p = t.location(in: v)
        return CGPoint(x: p.x, y: v.bounds.height - p.y)
    }

    private func press(_ n: SKNode, then: @escaping () -> Void) {
        Sound.shared.tap()
        n.run(.sequence([.scale(to: 0.88, duration: 0.06), .scale(to: 1, duration: 0.1)]))
        then()
    }

    private func select(_ p: Pos) {
        deselect()
        guard let piece = board?[p], piece.kind.isSwappable else { return }
        selected = p
        let path = CGPath(roundedRect: CGRect(x: -tile / 2 + 2, y: -tile / 2 + 2, width: tile - 4, height: tile - 4),
                          cornerWidth: tile * 0.2, cornerHeight: tile * 0.2, transform: nil)
        selectRing.path = path
        selectRing.fillColor = UIColor(hex: 0xFFE27A, alpha: 0.65)
        selectRing.strokeColor = UIColor(hex: 0xF2A100)
        selectRing.lineWidth = 4
        selectRing.glowWidth = 3
        selectRing.position = point(p)
        selectRing.isHidden = false
        selectRing.setScale(0.8)
        selectRing.run(.scale(to: 1, duration: 0.1))
        if let s = sprites[piece.id] {
            s.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.35), .scale(to: 1.0, duration: 0.35)])), withKey: "picked")
        }
        Sound.shared.select()
        host?.catSend(.look(x: lookX(point(p)), y: -0.6))
    }

    private func deselect() {
        if let p = selected, let piece = board?[p], let s = sprites[piece.id] {
            s.removeAction(forKey: "picked")
            s.setScale(1)
            decorate(s, piece.kind)
        }
        selected = nil
        selectRing.isHidden = true
    }

    /// -1 at the left edge of the screen to 1 at the right, from the cat's view.
    private func lookX(_ pt: CGPoint) -> Float {
        let catX = size.width * 0.27
        return Float((pt.x - catX) / (size.width * 0.6))
    }

    // MARK: - Moves

    private func attempt(_ a: Pos, _ b: Pos) {
        guard let board, board.inBounds(a), board.inBounds(b),
              let pa = board[a], let pb = board[b], let sa = sprites[pa.id], let sb = sprites[pb.id] else { return }
        busy = true
        hinting = false
        guard pa.kind.isSwappable, pb.kind.isSwappable else {
            wobble(sa); wobble(sb)
            Sound.shared.bump()
            busy = false
            return
        }
        let result = board.swap(a, b)
        let pA = point(a), pB = point(b)
        sa.zPosition = 2
        sb.zPosition = 1
        Sound.shared.swap()
        let t = 0.2
        if !result.swapped {
            // Swap and come back: nothing lost, just a gentle no.
            sa.run(.sequence([.move(to: pB, duration: t), .move(to: pA, duration: t)]))
            sb.run(.sequence([.move(to: pA, duration: t), .move(to: pB, duration: t)])) { [weak self] in
                Sound.shared.bump()
                self?.busy = false
            }
            return
        }
        movesLeft -= 1
        movesMade += 1
        updateMoves(bounce: true)
        sa.run(.move(to: pB, duration: t))
        sb.run(.move(to: pA, duration: t))
        run(.wait(forDuration: t + 0.02)) { [weak self] in
            self?.playWaves(result.waves, index: 0) {
                self?.afterMove(shuffle: result.shuffle)
            }
        }
        // The tip stays until a few moves have gone by.
        if movesMade == 3, let tip = tipNode, level.number > 1 {
            tip.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
            tipNode = nil
            scoreLabel.isHidden = false
            scoreLabel.alpha = 0
            scoreLabel.run(.fadeIn(withDuration: 0.4))
        }
    }

    private func wobble(_ s: SKNode) {
        s.run(.sequence([.rotate(byAngle: 0.15, duration: 0.05), .rotate(byAngle: -0.3, duration: 0.1), .rotate(toAngle: 0, duration: 0.05)]))
    }

    private func playWaves(_ waves: [Wave], index: Int, done: @escaping () -> Void) {
        guard index < waves.count else { done(); return }
        let wave = waves[index]
        let clearTime = animateClear(wave)
        run(.wait(forDuration: clearTime)) { [weak self] in
            guard let self else { return }
            let fallTime = self.animateFall(wave)
            self.run(.wait(forDuration: fallTime)) {
                self.playWaves(waves, index: index + 1, done: done)
            }
        }
    }

    /// Shows a wave's clears, blasts, and new specials. Returns how long to wait.
    private func animateClear(_ wave: Wave) -> TimeInterval {
        score += wave.points
        updateScore()
        var center = CGPoint.zero
        if !wave.matched.isEmpty {
            for p in wave.matched { center.x += point(p).x; center.y += point(p).y }
            center.x /= CGFloat(wave.matched.count); center.y /= CGFloat(wave.matched.count)
        } else if let first = wave.cleared.first {
            center = point(first.0)
        }
        host?.catSend(.look(x: lookX(center), y: -0.6))

        // Sound and praise.
        if !wave.cleared.isEmpty { Sound.shared.match(chain: wave.chain) }
        if !wave.blasts.isEmpty { Sound.shared.special() }
        let hasRainbow = wave.created.contains { $0.1.kind == .rainbow }
        if wave.chain >= 3 || hasRainbow || wave.blasts.count >= 2 {
            let (text, level) = praise(chain: wave.chain, rainbow: hasRainbow)
            floatPraise(text, at: CGPoint(x: boardRect.midX, y: boardRect.midY + tile))
            Sound.shared.say(text)
            host?.catSend(.cheer(level))
        } else if wave.biggest >= 4 {
            host?.catSend(.cheer(1))
        }

        // Blasts first, so the beams show over the pieces they clear.
        for b in wave.blasts { drawBlast(b) }

        // Each cleared piece pops, or flies to the goal card if it counts.
        for (i, (p, piece)) in wave.cleared.enumerated() {
            guard let s = sprites.removeValue(forKey: piece.id) else { continue }
            var goal: GoalKind?
            switch piece.kind {
            case let .gem(g, _): goal = .gem(g)
            case .box: goal = .box
            default: break
            }
            if let g = goal, let left = goalsLeft[g], left > 0 {
                goalsLeft[g] = left - 1
                fly(s, from: point(p), to: g, delay: Double(i % 8) * 0.03)
            } else {
                pop(s, at: point(p), color: color(of: piece.kind))
            }
        }
        for (p, layers) in wave.ice {
            guard let s = iceSprites[p] else { continue }
            burst(at: point(p), color: UIColor(hex: 0xBDE8FF), count: 10)
            if layers <= 0 {
                iceSprites[p] = nil
                s.run(.sequence([.group([.scale(to: 1.3, duration: 0.18), .fadeOut(withDuration: 0.18)]), .removeFromParent()]))
                if let left = goalsLeft[.ice], left > 0 {
                    goalsLeft[.ice] = left - 1
                    let ghost = SKSpriteNode(texture: PieceArt.iceTexture(layers: 1, size: tile))
                    ghost.size = CGSize(width: tile * 0.8, height: tile * 0.8)
                    pieceLayer.addChild(ghost)
                    fly(ghost, from: point(p), to: .ice, delay: 0)
                }
            } else {
                s.texture = PieceArt.iceTexture(layers: layers, size: tile)
                s.run(.sequence([.scale(to: 0.9, duration: 0.06), .scale(to: 1, duration: 0.1)]))
            }
        }
        for (p, piece) in wave.boxHits {
            guard let s = sprites[piece.id] else { continue }
            s.texture = PieceArt.texture(for: piece.kind, size: tile)
            wobble(s)
            burst(at: point(p), color: UIColor(hex: 0xD9A66B), count: 8)
        }
        // New specials appear where their match was.
        for (p, piece) in wave.created {
            let s = makeSprite(piece)
            s.position = point(p)
            s.setScale(0.1)
            s.run(.sequence([.wait(forDuration: 0.12), .scale(to: 1.25, duration: 0.14), .scale(to: 1, duration: 0.1)])) { [weak self] in
                self?.decorate(s, piece.kind)
            }
            sparkleRing(at: point(p))
        }
        if !wave.created.isEmpty { Sound.shared.special() }
        return wave.blasts.isEmpty ? 0.28 : 0.42
    }

    private func animateFall(_ wave: Wave) -> TimeInterval {
        var longest: TimeInterval = 0
        for (piece, _, to) in wave.falls {
            guard let s = sprites[piece.id] else { continue }
            let end = point(to)
            let d = s.position.y - end.y
            s.removeAction(forKey: "move")
            s.run(drop(to: end, distance: d), withKey: "move")
            longest = max(longest, 0.22 + 0.14 * Double(min(1, d / boardRect.height)) + 0.19)
        }
        for (piece, to, stack) in wave.spawns {
            let s = makeSprite(piece)
            let end = point(to)
            let startY = boardRect.maxY + tile * (CGFloat(stack) + 0.5)
            s.position = CGPoint(x: end.x, y: startY)
            let d = startY - end.y
            s.run(.sequence([.wait(forDuration: 0.03 * Double(stack)), drop(to: end, distance: d)]), withKey: "move")
            longest = max(longest, 0.03 * Double(stack) + 0.22 + 0.14 * Double(min(1, d / boardRect.height)) + 0.19)
        }
        return max(0.05, longest * 0.85)
    }

    private func afterMove(shuffle: [(Piece, Pos, Pos)]?) {
        if let shuffle {
            banner(tr("没有可以换的了，重新洗牌", "沒有可以換的了，重新洗牌", "No moves left. Shuffling!"), sub: nil, hold: 1.0)
            for (piece, _, to) in shuffle {
                guard let s = sprites[piece.id] else { continue }
                let m = SKAction.move(to: point(to), duration: 0.5)
                m.timingMode = .easeInEaseOut
                s.run(m)
            }
            run(.wait(forDuration: 0.7)) { [weak self] in self?.checkEnd() }
        } else {
            checkEnd()
        }
    }

    private func checkEnd() {
        if goalsLeft.values.allSatisfy({ $0 <= 0 }) {
            win()
        } else if movesLeft <= 0 {
            busy = true
            host?.catSend(.worry)
            run(.wait(forDuration: 0.5)) { [weak self] in self?.host?.sceneOutOfMoves() }
        } else {
            busy = false
            idle = 0
        }
    }

    // MARK: - Winning

    private func win() {
        busy = true
        Sound.shared.fanfare()
        host?.catSend(.celebrate)
        let stars: Int
        if usedExtra { stars = 1 }
        else if Double(movesLeft) >= Double(level.moves) * 0.35 { stars = 3 }
        else if Double(movesLeft) >= Double(level.moves) * 0.15 { stars = 2 }
        else { stars = 1 }
        let text = tr("过关啦！", "過關啦！", "Level clear!")
        Sound.shared.say(text)
        banner(text, sub: nil, hold: 1.3)
        // Leftover moves become striped pieces that go off: a little fireworks show.
        run(.wait(forDuration: 1.6)) { [weak self] in
            self?.fireworks(remaining: min(self?.movesLeft ?? 0, 5)) {
                guard let self else { return }
                self.score += self.movesLeft * 100
                self.updateScore()
                self.run(.wait(forDuration: 0.4)) {
                    self.host?.sceneWon(level: self.level.number, stars: stars, score: self.score)
                }
            }
        }
    }

    private func fireworks(remaining: Int, done: @escaping () -> Void) {
        guard let board else { done(); return }
        if remaining > 0, let (p, old, piece) = board.makeRandomStripe() {
            movesLeft -= 1
            updateMoves(bounce: true)
            sprites.removeValue(forKey: old.id)?.removeFromParent()
            let s = makeSprite(piece)
            s.position = point(p)
            sparkleRing(at: point(p))
            Sound.shared.note(10 + (5 - remaining), volume: 0.7)
            run(.wait(forDuration: 0.25)) { [weak self] in
                guard let self else { return }
                let waves = board.fire(at: p)
                self.playWaves(waves, index: 0) { self.fireworks(remaining: remaining - 1, done: done) }
            }
        } else if let p = board.poweredPositions.first {
            let waves = board.fire(at: p)
            playWaves(waves, index: 0) { [weak self] in self?.fireworks(remaining: 0, done: done) }
        } else {
            done()
        }
    }

    // MARK: - Celebration

    private let party = SKNode()

    /// Darkens the board and puts sun rays and confetti behind the cat, who
    /// sits on top in her own view. `center` is in UIKit points.
    func celebrate(around center: CGPoint) {
        party.removeAllChildren()
        party.removeFromParent()
        party.zPosition = 60
        addChild(party)
        let p = CGPoint(x: center.x, y: size.height - center.y)
        let dim = SKSpriteNode(color: UIColor(hex: 0x2A1208, alpha: 0.55), size: size)
        dim.anchorPoint = .zero
        dim.alpha = 0
        party.addChild(dim)
        dim.run(.fadeIn(withDuration: 0.35))
        let rays = SKSpriteNode(texture: Self.raysTexture())
        rays.size = CGSize(width: size.width * 1.6, height: size.width * 1.6)
        rays.position = p
        rays.alpha = 0
        rays.blendMode = .add
        party.addChild(rays)
        rays.run(.group([.fadeAlpha(to: 0.9, duration: 0.5), .repeatForever(.rotate(byAngle: -.pi * 2, duration: 24))]))
        let glow = SKSpriteNode(texture: PieceArt.dot)
        glow.size = CGSize(width: size.width * 0.9, height: size.width * 0.9)
        glow.color = UIColor(hex: 0xFFE9A8)
        glow.colorBlendFactor = 1
        glow.alpha = 0.7
        glow.position = p
        party.addChild(glow)
        // Confetti in the season's colors and gold.
        let c = SKEmitterNode()
        c.particleTexture = SKTexture(image: Self.confettiImage())
        c.particleBirthRate = 40
        c.numParticlesToEmit = 160
        c.particleLifetime = 5
        c.position = CGPoint(x: size.width / 2, y: size.height + 10)
        c.particlePositionRange = CGVector(dx: size.width, dy: 0)
        c.emissionAngle = -.pi / 2
        c.emissionAngleRange = 0.6
        c.particleSpeed = 160; c.particleSpeedRange = 80
        c.yAcceleration = -60
        c.particleRotationRange = .pi * 2
        c.particleRotationSpeed = 3
        c.particleScale = 0.5; c.particleScaleRange = 0.25
        c.particleColorBlendFactor = 1
        c.particleColorSequence = nil
        c.particleColor = UIColor(hex: 0xF2C14E)
        c.particleColorRedRange = 0.4; c.particleColorGreenRange = 0.6; c.particleColorBlueRange = 0.8
        party.addChild(c)
    }

    func endCelebration() {
        party.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent(), .run { [weak self] in
            self?.party.removeAllChildren(); self?.party.alpha = 1 }]))
    }

    private static func raysTexture() -> SKTexture {
        let s: CGFloat = 512
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: s, height: s), format: f).image { r in
            let ctx = r.cgContext
            let c = CGPoint(x: s / 2, y: s / 2)
            ctx.saveGState()
            for i in 0..<16 {
                let a0 = CGFloat(i) / 16 * .pi * 2
                ctx.move(to: c)
                ctx.addArc(center: c, radius: s / 2, startAngle: a0, endAngle: a0 + .pi / 16, clockwise: false)
                ctx.closePath()
            }
            ctx.clip()
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor(hex: 0xFFE9A8, alpha: 0.55).cgColor, UIColor(hex: 0xFFC94A, alpha: 0).cgColor] as CFArray,
                               locations: [0, 1])!
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: s / 2, options: [])
            ctx.restoreGState()
        }
        return SKTexture(image: img)
    }

    private static func confettiImage() -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 14, height: 22), format: f).image { r in
            r.cgContext.setFillColor(UIColor.white.cgColor)
            r.cgContext.fill(CGRect(x: 0, y: 0, width: 14, height: 22))
        }
    }

    // MARK: - Effects

    private func color(of kind: Kind) -> UIColor {
        switch kind {
        case let .gem(g, _): return g.palette.base
        case .rainbow: return UIColor(hex: 0xFFD21E)
        case .box: return UIColor(hex: 0xD9A66B)
        }
    }

    private func pop(_ s: SKSpriteNode, at p: CGPoint, color: UIColor) {
        s.removeAllActions()
        s.run(.sequence([.scale(to: 1.25, duration: 0.08), .group([.scale(to: 0.1, duration: 0.16), .fadeOut(withDuration: 0.16)]), .removeFromParent()]))
        burst(at: p, color: color, count: 7)
    }

    private func burst(at p: CGPoint, color: UIColor, count: Int) {
        for _ in 0..<count {
            let d = SKSpriteNode(texture: PieceArt.dot)
            d.size = CGSize(width: tile * 0.28, height: tile * 0.28)
            d.color = color
            d.colorBlendFactor = 1
            d.position = p
            fx.addChild(d)
            let a = CGFloat.random(in: 0..<(.pi * 2))
            let r = CGFloat.random(in: tile * 0.4...tile * 0.9)
            let move = SKAction.moveBy(x: cos(a) * r, y: sin(a) * r, duration: 0.35)
            move.timingMode = .easeOut
            d.run(.sequence([.group([move, .fadeOut(withDuration: 0.35), .scale(to: 0.3, duration: 0.35)]), .removeFromParent()]))
        }
    }

    private func sparkleRing(at p: CGPoint) {
        for i in 0..<8 {
            let s = SKSpriteNode(texture: PieceArt.star)
            s.size = CGSize(width: tile * 0.35, height: tile * 0.35)
            s.color = UIColor(hex: 0xFFE27A)
            s.colorBlendFactor = 0.6
            s.position = p
            fx.addChild(s)
            let a = CGFloat(i) / 8 * .pi * 2
            let move = SKAction.moveBy(x: cos(a) * tile * 0.8, y: sin(a) * tile * 0.8, duration: 0.4)
            move.timingMode = .easeOut
            s.run(.sequence([.group([move, .rotate(byAngle: .pi, duration: 0.4), .fadeOut(withDuration: 0.4)]), .removeFromParent()]))
        }
    }

    /// A counted piece flies in an arc to its row on the goal card.
    private func fly(_ s: SKSpriteNode, from: CGPoint, to goal: GoalKind, delay: TimeInterval) {
        guard let row = goalRows.first(where: { $0.kind == goal }) else { s.removeFromParent(); return }
        s.removeAllActions()
        s.removeFromParent()
        s.position = from
        s.zPosition = 5
        fx.addChild(s)
        let target = row.icon.convert(CGPoint.zero, to: self)
        let path = UIBezierPath()
        path.move(to: from)
        let mid = CGPoint(x: (from.x + target.x) / 2 + (from.x < target.x ? -tile : tile), y: max(from.y, target.y) + tile * 1.5)
        path.addQuadCurve(to: target, controlPoint: mid)
        let follow = SKAction.follow(path.cgPath, asOffset: false, orientToPath: false, duration: 0.6)
        follow.timingMode = .easeIn
        s.run(.sequence([
            .wait(forDuration: delay),
            .scale(to: 1.2, duration: 0.08),
            .group([follow, .scale(to: 0.7, duration: 0.6)]),
            .run { [weak self] in
                guard let self else { return }
                self.shownLeft[goal] = max(0, (self.shownLeft[goal] ?? 0) - 1)
                self.updateGoal(goal, bounce: true)
                if self.shownLeft[goal] == 0 { Sound.shared.note(12, volume: 0.6) }
            },
            .removeFromParent(),
        ]))
    }

    private func drawBlast(_ b: Blast) {
        func beam(_ rect: CGRect, horizontal: Bool) {
            let n = SKSpriteNode(color: UIColor(hex: 0xFFF6C8), size: rect.size)
            n.position = CGPoint(x: rect.midX, y: rect.midY)
            n.blendMode = .add
            n.alpha = 0.95
            fx.addChild(n)
            if horizontal { n.yScale = 0.2 } else { n.xScale = 0.2 }
            let grow = horizontal ? SKAction.scaleY(to: 1, duration: 0.1) : SKAction.scaleX(to: 1, duration: 0.1)
            n.run(.sequence([grow, .fadeOut(withDuration: 0.3), .removeFromParent()]))
        }
        switch b {
        case let .row(r, _):
            let y = point(Pos(c: 0, r: r)).y
            beam(CGRect(x: boardRect.minX, y: y - tile * 0.35, width: boardRect.width, height: tile * 0.7), horizontal: true)
        case let .column(c, _):
            let x = point(Pos(c: c, r: 0)).x
            beam(CGRect(x: x - tile * 0.35, y: boardRect.minY, width: tile * 0.7, height: boardRect.height), horizontal: false)
        case let .square(center, radius):
            let ring = SKShapeNode(circleOfRadius: tile * (CGFloat(radius) + 0.5))
            ring.position = point(center)
            ring.strokeColor = UIColor(hex: 0xFFD45A)
            ring.lineWidth = 8
            ring.glowWidth = 6
            ring.fillColor = UIColor(hex: 0xFFF3B0, alpha: 0.5)
            ring.setScale(0.2)
            fx.addChild(ring)
            ring.run(.sequence([.scale(to: 1, duration: 0.18), .fadeOut(withDuration: 0.25), .removeFromParent()]))
            burst(at: point(center), color: UIColor(hex: 0xFFC61E), count: 16)
        case let .color(from, targets):
            for t in targets {
                let line = SKShapeNode()
                let path = CGMutablePath()
                path.move(to: point(from)); path.addLine(to: point(t))
                line.path = path
                line.strokeColor = UIColor(hex: 0xFFF0A0)
                line.lineWidth = 4
                line.glowWidth = 4
                line.blendMode = .add
                fx.addChild(line)
                line.run(.sequence([.wait(forDuration: 0.15), .fadeOut(withDuration: 0.25), .removeFromParent()]))
            }
        case let .everything(from):
            let flash = SKSpriteNode(color: .white, size: boardRect.size)
            flash.position = CGPoint(x: boardRect.midX, y: boardRect.midY)
            fx.addChild(flash)
            flash.run(.sequence([.fadeOut(withDuration: 0.5), .removeFromParent()]))
            burst(at: point(from), color: UIColor(hex: 0xFFD21E), count: 24)
        }
    }

    private func praise(chain: Int, rainbow: Bool) -> (String, Int) {
        if rainbow { return (tr("哇！彩虹球！", "哇！彩虹球！", "Wow! A rainbow!"), 3) }
        switch chain {
        case ...3: return ([tr("好！", "好！", "Good!"), tr("不错！", "不錯！", "Nice!")].randomElement()!, 1)
        case 4: return ([tr("真棒！", "真棒！", "Great!"), tr("好厉害！", "好厲害！", "Wonderful!")].randomElement()!, 2)
        default: return ([tr("太厉害了！", "太厲害了！", "Amazing!"), tr("喵～完美！", "喵～完美！", "Purr-fect!")].randomElement()!, 3)
        }
    }

    private func floatPraise(_ text: String, at p: CGPoint) {
        let n = Label.node(text, size: 46, color: UIColor(hex: 0xFFD23A), stroke: UIColor(hex: 0x8A2A10), strokeWidth: 0.2, shadow: true)
        n.position = p
        n.zPosition = 10
        n.setScale(0.3)
        fx.addChild(n)
        let up = SKAction.moveBy(x: 0, y: tile * 0.8, duration: 1.0)
        up.timingMode = .easeOut
        n.run(.sequence([.scale(to: 1.15, duration: 0.15), .scale(to: 1, duration: 0.1),
                         .group([up, .sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.4)])]), .removeFromParent()]))
    }

    /// A big ribbon across the board with a title and an optional line under it.
    private func banner(_ title: String, sub: String?, hold: TimeInterval) {
        let node = SKNode()
        node.zPosition = 40
        let h: CGFloat = sub == nil ? 92 : 128
        let bg = SKSpriteNode(texture: Label.panel(size: CGSize(width: size.width - 30, height: h), radius: 26,
                                                   fill: UIColor(hex: 0xC8202E), border: UIColor(hex: 0xF2C14E), borderWidth: 4,
                                                   gradient: UIColor(hex: 0xE84A4A)))
        node.addChild(bg)
        let t = Label.node(title, size: 40, color: .white, stroke: UIColor(hex: 0x7A0E1E), strokeWidth: 0.12)
        t.position = CGPoint(x: 0, y: sub == nil ? 0 : 20)
        t.zPosition = 1
        node.addChild(t)
        if let sub {
            let s = Label.node(sub, size: 24, color: UIColor(hex: 0xFFE7A8), weight: .bold)
            s.position = CGPoint(x: 0, y: -28)
            s.zPosition = 1
            if s.size.width > size.width - 60 { s.setScale((size.width - 60) / s.size.width) }
            node.addChild(s)
        }
        node.position = CGPoint(x: size.width / 2, y: boardRect.midY + tile * 0.5)
        node.alpha = 0
        node.setScale(0.6)
        fx.addChild(node)
        node.run(.sequence([.group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.25)]),
                            .wait(forDuration: hold),
                            .group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: 30, duration: 0.3)]),
                            .removeFromParent()]))
    }

    // MARK: - Hints

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(0.1, currentTime - lastUpdate)
        lastUpdate = currentTime
        guard playing, !busy else { return }
        idle += dt
        // Testing and screenshots: CATCART_AUTOPLAY=1 plays the hinted move by itself.
        if Self.autoplay && idle > 1.0, let board, let (a, b) = board.findMove() {
            idle = 0
            clearHint()
            attempt(a, b)
            return
        }
        // After a quiet while, show a move. Sooner on the first level.
        let wait: TimeInterval = level.number <= 2 ? 4 : 8
        if idle > wait && !hinting { showHint(spoken: false) }
    }

    private func showHint(spoken: Bool) {
        guard !busy, let board, let (a, b) = board.findMove() else { return }
        clearHint()
        hinting = true
        if spoken { Sound.shared.say(tr("试试这两个", "試試這兩個", "Try these two")) }
        for p in [a, b] {
            if let piece = board[p], let s = sprites[piece.id] {
                s.run(.repeatForever(.sequence([.scale(to: 1.18, duration: 0.4), .scale(to: 0.95, duration: 0.4)])), withKey: "hint")
            }
        }
        // A hand shows the move: press on one, slide to the other.
        hintPaw.texture = PieceArt.hand
        hintPaw.size = CGSize(width: tile * 0.9, height: tile * 0.9)
        hintPaw.anchorPoint = CGPoint(x: 0.3, y: 0.9)
        hintPaw.isHidden = false
        hintPaw.alpha = 0
        let pa = point(a), pb = point(b)
        let off = CGPoint(x: tile * 0.05, y: -tile * 0.1)
        hintPaw.position = CGPoint(x: pa.x + off.x, y: pa.y + off.y)
        let slide = SKAction.move(to: CGPoint(x: pb.x + off.x, y: pb.y + off.y), duration: 0.7)
        slide.timingMode = .easeInEaseOut
        hintPaw.run(.repeatForever(.sequence([
            .move(to: CGPoint(x: pa.x + off.x, y: pa.y + off.y), duration: 0),
            .fadeIn(withDuration: 0.2), .scale(to: 0.9, duration: 0.15), slide, .scale(to: 1, duration: 0.15),
            .wait(forDuration: 0.3), .fadeOut(withDuration: 0.25), .wait(forDuration: 0.5),
        ])), withKey: "hint")
    }

    private func clearHint() {
        guard hinting else { return }
        hinting = false
        hintPaw.removeAllActions()
        hintPaw.isHidden = true
        for s in sprites.values where s.action(forKey: "hint") != nil {
            s.removeAction(forKey: "hint")
            s.setScale(1)
        }
        if let board {
            for p in board.poweredPositions { if let piece = board[p], let s = sprites[piece.id] { decorate(s, piece.kind) } }
        }
    }

    // MARK: - HUD art

    private static func pauseTexture() -> SKTexture {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 3
        let img = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60), format: fmt).image { r in
            let ctx = r.cgContext
            ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 5, color: UIColor(white: 0, alpha: 0.25).cgColor)
            ctx.setFillColor(UIColor(hex: 0xFFF6E6).cgColor)
            ctx.fillEllipse(in: CGRect(x: 4, y: 3, width: 52, height: 52))
            ctx.setShadow(offset: .zero, blur: 0)
            ctx.setStrokeColor(UIColor(hex: 0xC98A3D).cgColor)
            ctx.setLineWidth(3.5)
            ctx.strokeEllipse(in: CGRect(x: 5.5, y: 4.5, width: 49, height: 49))
            ctx.setFillColor(UIColor(hex: 0x6B3A1F).cgColor)
            ctx.addPath(UIBezierPath(roundedRect: CGRect(x: 20, y: 17, width: 7, height: 24), cornerRadius: 3).cgPath)
            ctx.addPath(UIBezierPath(roundedRect: CGRect(x: 33, y: 17, width: 7, height: 24), cornerRadius: 3).cgPath)
            ctx.fillPath()
        }
        return SKTexture(image: img)
    }

    private static func movesTexture() -> SKTexture {
        Label.panel(size: CGSize(width: 84, height: 64), radius: 22, fill: UIColor(hex: 0xC8202E),
                    border: UIColor(hex: 0xF2C14E), borderWidth: 3.5, gradient: UIColor(hex: 0xEE5A4A))
    }

    private static func hintTexture() -> SKTexture {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 3
        let img = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 60), format: fmt).image { r in
            let ctx = r.cgContext
            let rect = CGRect(x: 4, y: 4, width: 120, height: 50)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 25)
            ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 5, color: UIColor(white: 0, alpha: 0.25).cgColor)
            ctx.setFillColor(UIColor(hex: 0xFFC21E).cgColor)
            ctx.addPath(path.cgPath); ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0)
            ctx.setStrokeColor(UIColor(hex: 0xB86E00).cgColor)
            ctx.setLineWidth(3)
            ctx.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 23.5).cgPath); ctx.strokePath()
            if let bulb = UIImage(systemName: "lightbulb.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .bold))?
                .withTintColor(UIColor(hex: 0x6B3A1F), renderingMode: .alwaysOriginal) {
                bulb.draw(at: CGPoint(x: 20, y: 29 - bulb.size.height / 2))
            }
            let s = NSAttributedString(string: tr("提示", "提示", "Hint"), attributes: [
                .font: Label.font(24), .foregroundColor: UIColor(hex: 0x6B3A1F)])
            let sz = s.size()
            s.draw(at: CGPoint(x: 48 + (66 - sz.width) / 2, y: 29 - sz.height / 2))
        }
        return SKTexture(image: img)
    }

    private static func goalCardTexture(size: CGSize) -> SKTexture {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 3
        let canvas = CGSize(width: size.width + 20, height: size.height + 20)
        let img = UIGraphicsImageRenderer(size: canvas, format: fmt).image { r in
            let ctx = r.cgContext
            let rect = CGRect(x: 10, y: 8, width: size.width, height: size.height)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 22)
            ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 8, color: UIColor(white: 0, alpha: 0.22).cgColor)
            ctx.setFillColor(UIColor(hex: 0xFFF8EC).cgColor)
            ctx.addPath(path.cgPath); ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0)
            // Red header strip.
            ctx.saveGState()
            ctx.addPath(path.cgPath); ctx.clip()
            ctx.setFillColor(UIColor(hex: 0xC8202E).cgColor)
            ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 42))
            ctx.restoreGState()
            ctx.setStrokeColor(UIColor(hex: 0xE2A93B).cgColor)
            ctx.setLineWidth(3.5)
            ctx.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 1.75, dy: 1.75), cornerRadius: 20).cgPath)
            ctx.strokePath()
        }
        return SKTexture(image: img)
    }
}

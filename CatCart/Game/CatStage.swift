import SceneKit
import UIKit

// The cat, in 3D, sitting on a red silk cushion. She keeps the player company:
// she watches where you play, blinks slowly at you, cheers for big matches,
// and purrs when you tap her. Her model and fur come from the Blender pipeline
// (see AGENTS.md, "Kitten asset"); everything here only moves her parts.

/// A damped spring that chases a goal; the motion feels alive instead of tweened.
struct Spring {
    var value: Float = 0
    var speed: Float = 0
    let stiffness: Float
    let damping: Float

    init(_ stiffness: Float, _ damping: Float) { self.stiffness = stiffness; self.damping = damping }

    mutating func step(toward goal: Float, dt: Float) {
        speed += ((goal - value) * stiffness - speed * damping) * dt
        value += speed * dt
    }

    mutating func kick(_ amount: Float) { speed += amount }
}

final class CatStage: NSObject, SCNSceneRendererDelegate {
    enum Event {
        case look(x: Float, y: Float)
        case cheer(Int)
        case pet
        case celebrate
        case worry
    }

    let view = SCNView(frame: .zero)
    private let scene = SCNScene()
    private let root = SCNNode()          // hops and spins
    private let holder = SCNNode()        // the kitten sits in here
    private var kitten: SCNNode?
    private var head: SCNNode?
    private var headRest = SCNVector3Zero
    private var tail: SCNNode?
    private var tailRest = SCNVector3Zero
    private var tailTip: SCNNode?
    private var tailTipRest = SCNVector3Zero
    private var ears: [SCNNode] = []
    private var earRests: [SCNVector3] = []
    private var eyes: [SCNNode] = []
    private let hearts = SCNNode()
    private var heartSystem: SCNParticleSystem?
    private static var models: [CatChoice: SCNNode] = [:]

    // Everything below is touched only on SceneKit's render thread, except
    // `pending`, which is guarded by the lock.
    private let lock = NSLock()
    private var pending: [Event] = []
    private var lastTime: TimeInterval = 0
    private var clock: Float = 0
    private var headYaw = Spring(120, 13)
    private var headPitch = Spring(120, 13)
    private var headRoll = Spring(90, 10)
    private var hop = Spring(260, 9)
    private var spin = Spring(40, 9)
    private var squash = Spring(300, 12)
    private var earPitch = [Spring(300, 13), Spring(300, 13)]
    private var earFlick = [Spring(500, 15), Spring(500, 15)]
    private var earWait: [Float] = [2, 3.5]
    private var tailYaw = Spring(60, 5)
    private var tailPitch = Spring(80, 8)
    private var lookYaw: Float = 0
    private var lookPitch: Float = 0
    private var lookHold: Float = 0
    private var glanceWait: Float = 3
    private var blinkWait: Float = 2
    private var blinkClock: Float = -1
    private var blinkLength: Float = 0.16
    /// Seconds left of the happy squint, the petting, and the worried look.
    private var happy: Float = 0
    private var petting: Float = 0
    private var worried: Float = 0
    private var hopsLeft = 0
    private var hopWait: Float = 0
    private var spinTarget: Float = 0
    /// The model faces -z; she is turned round to face the camera.
    private let facing: Float = .pi

    override init() {
        super.init()
        view.scene = scene
        view.backgroundColor = .clear
        view.isOpaque = false
        scene.background.contents = UIColor.clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.isPlaying = true
        view.delegate = self
        view.isUserInteractionEnabled = true
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        buildCamera()
        buildLights()
        buildCushion()
        scene.rootNode.addChildNode(root)
        root.addChildNode(holder)
        holder.position = SCNVector3(0, 0.1, 0)
        setCat(Store.shared.cat)
        buildHearts()
    }

    func send(_ e: Event) {
        lock.lock(); pending.append(e); lock.unlock()
    }

    @objc private func tapped() {
        send(.pet)
        Sound.shared.purr(true)
        Sound.shared.tap()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { Sound.shared.purr(false) }
    }

    // MARK: - Building

    private func buildCamera() {
        let cam = SCNCamera()
        cam.fieldOfView = 26
        cam.projectionDirection = .vertical
        cam.zNear = 0.1
        cam.zFar = 50
        let node = SCNNode()
        node.camera = cam
        node.position = SCNVector3(0, 0.95, 4.2)
        node.look(at: SCNVector3(0, 0.52, 0))
        scene.rootNode.addChildNode(node)
        view.pointOfView = node
        cameraNode = node
    }

    private var cameraNode: SCNNode?

    /// Closer beside the board, wider on the home and win screens.
    func frame(close: Bool) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.5
        cameraNode?.camera?.fieldOfView = close ? 21 : 26
        cameraNode?.position = SCNVector3(0, close ? 0.9 : 0.95, 4.2)
        cameraNode?.look(at: SCNVector3(0, close ? 0.56 : 0.52, 0))
        SCNTransaction.commit()
    }

    private func buildLights() {
        let key = SCNLight()
        key.type = .directional
        key.intensity = 950
        key.color = UIColor(hex: 0xFFF1DC)
        key.castsShadow = true
        key.shadowMode = .deferred
        key.shadowColor = UIColor(white: 0, alpha: 0.28)
        key.shadowRadius = 6
        key.shadowSampleCount = 8
        key.orthographicScale = 2
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.eulerAngles = SCNVector3(-0.9, -0.45, 0)
        scene.rootNode.addChildNode(keyNode)

        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = 650
        rim.color = UIColor(hex: 0xFFE4F0)
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.eulerAngles = SCNVector3(-0.5, .pi * 0.85, 0)
        scene.rootNode.addChildNode(rimNode)

        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 520
        amb.color = UIColor(hex: 0xEEF0FF)
        let ambNode = SCNNode()
        ambNode.light = amb
        scene.rootNode.addChildNode(ambNode)
    }

    private func buildCushion() {
        let silk = SCNMaterial()
        silk.lightingModel = .blinn
        silk.diffuse.contents = UIColor(hex: 0xC8202E)
        silk.specular.contents = UIColor(hex: 0xFF9A8A)
        silk.shininess = 0.35
        let gold = SCNMaterial()
        gold.lightingModel = .blinn
        gold.diffuse.contents = UIColor(hex: 0xE2A93B)
        gold.specular.contents = UIColor(hex: 0xFFF0C0)
        gold.shininess = 0.6

        let pillow = SCNNode()
        // A puffy square cushion: a rounded box squashed flat, gold piping round it.
        let body = SCNBox(width: 1.3, height: 0.3, length: 1.0, chamferRadius: 0.14)
        body.chamferSegmentCount = 8
        body.materials = [silk]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position = SCNVector3(0, 0.0, 0)
        pillow.addChildNode(bodyNode)
        for (x, z, w, l) in [(0.0, 0.5, 1.02, 0.03), (0.0, -0.5, 1.02, 0.03), (0.65, 0.0, 0.03, 0.72), (-0.65, 0.0, 0.03, 0.72)] {
            let b = SCNBox(width: CGFloat(w), height: 0.035, length: CGFloat(l), chamferRadius: 0.015)
            b.materials = [gold]
            let n = SCNNode(geometry: b)
            n.position = SCNVector3(Float(x), 0.0, Float(z))
            pillow.addChildNode(n)
        }
        // Tassels at the corners.
        for (x, z) in [(0.6, 0.45), (-0.6, 0.45), (0.6, -0.45), (-0.6, -0.45)] {
            let knot = SCNSphere(radius: 0.05)
            knot.materials = [gold]
            let k = SCNNode(geometry: knot)
            k.position = SCNVector3(Float(x) * 1.03, 0.0, Float(z) * 1.05)
            pillow.addChildNode(k)
            let strand = SCNCone(topRadius: 0.025, bottomRadius: 0.06, height: 0.16)
            strand.materials = [gold]
            let s = SCNNode(geometry: strand)
            s.position = SCNVector3(Float(x) * 1.08, -0.08, Float(z) * 1.1)
            pillow.addChildNode(s)
        }
        pillow.position = SCNVector3(0, -0.05, 0)
        scene.rootNode.addChildNode(pillow)

        // A floor that shows only shadows, so the cushion sits on the scenery.
        let floor = SCNPlane(width: 6, height: 6)
        let shadowOnly = SCNMaterial()
        shadowOnly.lightingModel = .shadowOnly
        floor.materials = [shadowOnly]
        let f = SCNNode(geometry: floor)
        f.eulerAngles.x = -.pi / 2
        f.position = SCNVector3(0, -0.2, 0)
        scene.rootNode.addChildNode(f)
    }

    private func buildHearts() {
        let ps = SCNParticleSystem()
        let img = UIImage(systemName: "heart.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 64, weight: .bold))!
            .withTintColor(UIColor(hex: 0xFF5A7A), renderingMode: .alwaysOriginal).flattened()
        ps.particleImage = img
        ps.birthRate = 0
        ps.particleLifeSpan = 1.6
        ps.particleSize = 0.09
        ps.particleSizeVariation = 0.03
        ps.emitterShape = SCNSphere(radius: 0.25)
        ps.particleVelocity = 0.5
        ps.particleVelocityVariation = 0.2
        ps.emittingDirection = SCNVector3(0, 1, 0)
        ps.spreadingAngle = 35
        ps.acceleration = SCNVector3(0, 0.2, 0)
        ps.blendMode = .alpha
        ps.isLightingEnabled = false
        let fade = CAKeyframeAnimation()
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.15, 0.7, 1]
        ps.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        hearts.position = SCNVector3(0, 1.1, 0.2)
        hearts.addParticleSystem(ps)
        scene.rootNode.addChildNode(hearts)
        heartSystem = ps
    }

    func setCat(_ choice: CatChoice) {
        kitten?.removeFromParentNode()
        kitten = nil; head = nil; tail = nil; tailTip = nil
        ears = []; earRests = []; eyes = []
        if Self.models[choice] == nil,
           let url = Bundle.main.url(forResource: choice.modelName, withExtension: "scn"),
           let s = try? SCNScene(url: url, options: nil) {
            Self.models[choice] = s.rootNode.childNode(withName: "kitten", recursively: true) ?? s.rootNode
        }
        guard let model = Self.models[choice] else { return }
        let k = model.clone()
        k.eulerAngles.y = facing
        holder.addChildNode(k)
        kitten = k
        head = k.childNode(withName: "head", recursively: true)
        headRest = head?.eulerAngles ?? SCNVector3Zero
        if let t = k.childNode(withName: "tail", recursively: true) {
            t.eulerAngles.x -= 0.5
            tail = t
            tailRest = t.eulerAngles
            if let tip = t.childNode(withName: "tailTip", recursively: true) {
                tailTip = tip
                tailTipRest = tip.eulerAngles
            }
        }
        for name in ["earL", "earR"] {
            if let e = k.childNode(withName: name, recursively: true) { ears.append(e); earRests.append(e.eulerAngles) }
        }
        if ears.count != 2 { ears = []; earRests = [] }
        eyes = ["eyeL", "eyeR"].compactMap { k.childNode(withName: $0, recursively: true) }
        k.enumerateHierarchy { n, _ in n.castsShadow = n.name != "fur" }
        // A little pop as the new cat appears.
        holder.scale = SCNVector3(0.85, 0.85, 0.85)
        holder.runAction(.scale(to: 1, duration: 0.35), forKey: "pop")
    }

    // MARK: - Motion (render thread)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(lastTime == 0 ? 1.0 / 60 : min(0.05, time - lastTime))
        lastTime = time
        clock += dt
        lock.lock(); let events = pending; pending.removeAll(); lock.unlock()
        for e in events { handle(e) }
        update(dt)
    }

    private func handle(_ e: Event) {
        switch e {
        case let .look(x, y):
            // + yaw turns her nose to her own left, which is screen right once she faces us.
            lookYaw = max(-0.55, min(0.55, x * 0.6))
            lookPitch = max(-0.35, min(0.2, -y * 0.35))
            lookHold = 1.6
        case let .cheer(level):
            happy = max(happy, 0.6 + Float(level) * 0.4)
            hopsLeft = max(hopsLeft, level >= 3 ? 2 : 1)
            hopWait = 0
            for i in 0..<earFlick.count { earFlick[i].kick(i == 0 ? 6 : -6) }
            tailYaw.kick(4)
        case .pet:
            petting = 2.2
            happy = max(happy, 2.2)
            squash.kick(-1.2)
        case .celebrate:
            happy = 3.5
            hopsLeft = 3
            hopWait = 0
            spinTarget += .pi * 2
        case .worry:
            worried = 2.0
        }
    }

    private func update(_ dt: Float) {
        happy = max(0, happy - dt)
        petting = max(0, petting - dt)
        worried = max(0, worried - dt)

        // Hops: a kick upward, the next once she's down.
        hopWait -= dt
        if hopsLeft > 0 && hopWait <= 0 && hop.value < 0.02 {
            hop.kick(3.2)
            squash.kick(2.0)
            hopsLeft -= 1
            hopWait = 0.42
        }
        hop.step(toward: 0, dt: dt)
        if hop.value < 0 { hop.value = 0; if hop.speed < 0 { squash.kick(hop.speed * 0.4); hop.speed = 0 } }
        squash.step(toward: 0, dt: dt)
        spin.step(toward: spinTarget, dt: dt)
        root.position.y = hop.value * 0.35
        root.eulerAngles.y = spin.value
        let breath: Float = 1 + 0.012 * sin(clock * 2.3)
        let sq = max(-0.12, min(0.12, squash.value * 0.06))
        holder.scale = SCNVector3(1 - sq * 0.5, breath * (1 + sq), 1 - sq * 0.5)

        // Where she looks: at the last match for a moment, otherwise a slow
        // curious tilt and now and then a glance to the side.
        lookHold -= dt
        if lookHold <= 0 {
            glanceWait -= dt
            if glanceWait <= 0 {
                lookYaw = Float.random(in: -0.35...0.35)
                lookPitch = Float.random(in: -0.08...0.12)
                lookHold = Float.random(in: 0.8...1.8)
                glanceWait = Float.random(in: 2.5...5.5)
            } else {
                lookYaw *= max(0, 1 - dt * 2)
                lookPitch *= max(0, 1 - dt * 2)
            }
        }
        var pitchGoal = lookPitch
        var rollGoal: Float = 0.14 * sin(clock * 0.6)
        if petting > 0 { rollGoal = 0.28; pitchGoal = 0.1 }
        if worried > 0 { pitchGoal = -0.25; rollGoal = 0.1 }
        if happy > 0 && petting == 0 { pitchGoal = 0.15 }
        headYaw.step(toward: lookYaw, dt: dt)
        headPitch.step(toward: pitchGoal, dt: dt)
        headRoll.step(toward: rollGoal, dt: dt)
        if let head {
            head.eulerAngles = SCNVector3(headRest.x - headPitch.value, headRest.y + headYaw.value, headRest.z + headRoll.value)
        }

        // Ears: flick now and then, perk up when happy, flatten a bit when worried.
        for i in 0..<ears.count {
            let dir: Float = i == 0 ? 1 : -1
            earWait[i] -= dt
            if earWait[i] <= 0 {
                earFlick[i].kick(dir * Float.random(in: 5...8))
                earWait[i] = Float.random(in: 1.5...4.5)
            }
            let pin: Float = worried > 0 ? 0.6 : (happy > 0 ? -0.1 : 0)
            earPitch[i].step(toward: pin, dt: dt)
            earFlick[i].step(toward: 0, dt: dt)
            earFlick[i].value = max(-0.5, min(0.5, earFlick[i].value))
            let r = earRests[i]
            ears[i].eulerAngles = SCNVector3(r.x + earPitch[i].value, r.y, r.z + earFlick[i].value)
        }

        // Tail: a slow sway, quicker and higher when happy.
        if let tail {
            let rate: Float = happy > 0 ? 2.2 : 0.8
            let amount: Float = happy > 0 ? 0.45 : 0.3
            let sway = amount * (sin(clock * rate) + 0.4 * sin(clock * rate * 2.3 + 1)) / 1.4
            tailYaw.step(toward: 0, dt: dt)
            tailPitch.step(toward: happy > 0 ? -0.25 : (worried > 0 ? 0.4 : 0), dt: dt)
            tail.eulerAngles.x = tailRest.x + tailPitch.value
            tail.eulerAngles.y = tailRest.y + sway + tailYaw.value
            if let tailTip {
                tailTip.eulerAngles.y = tailTipRest.y + 0.5 * amount * sin(clock * rate - 0.8)
            }
        }

        updateEyes(dt)

        heartSystem?.birthRate = petting > 1.2 ? 6 : (happy > 2.5 ? 4 : 0)
    }

    private func updateEyes(_ dt: Float) {
        guard !eyes.isEmpty else { return }
        // Happy: a content squint. Petting: eyes nearly shut, like a purring cat.
        var open: Float = 1
        if petting > 0 { open = 0.22 } else if happy > 0 { open = 0.5 }
        if blinkClock < 0 {
            blinkWait -= dt
            if blinkWait <= 0 {
                blinkClock = 0
                blinkLength = Float.random(in: 0...1) < 0.2 ? 1.3 : 0.16
                blinkWait = Float.random(in: 2.5...5.5)
            }
        } else {
            blinkClock += dt
            let t = min(1, blinkClock / blinkLength)
            if blinkLength > 0.5 {
                let close = min(1, t / 0.3) * (t < 0.7 ? 1 : max(0, 1 - (t - 0.7) / 0.3))
                open = min(open, 1 - 0.75 * close)
            } else {
                open = min(open, max(0.08, abs(t - 0.5) * 2))
            }
            if t >= 1 { blinkClock = -1 }
        }
        for e in eyes { e.scale.y = open }
    }
}

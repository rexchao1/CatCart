import SpriteKit
import UIKit

// The painted scenery behind everything: one picture per season, in the style
// of a soft ink-wash landscape, plus drifting petals, fireflies, leaves, or snow.
// Painted in code at launch for the phone's exact screen.

extension Season {
    var name: String {
        switch self {
        case .spring: return tr("春 · 樱花园", "春 · 櫻花園", "Spring Garden")
        case .summer: return tr("夏 · 荷花池", "夏 · 荷花池", "Summer Pond")
        case .autumn: return tr("秋 · 赏月", "秋 · 賞月", "Autumn Moon")
        case .winter: return tr("冬 · 梅花雪", "冬 · 梅花雪", "Winter Plum")
        }
    }

    fileprivate var sky: (UInt32, UInt32) {
        switch self {
        case .spring: return (0xFFD6E4, 0xFFF4EC)
        case .summer: return (0xA9DDF0, 0xEEF9F2)
        case .autumn: return (0xF7B98A, 0xFFEBD6)
        case .winter: return (0xC4DAF2, 0xF4F8FF)
        }
    }

    fileprivate var hills: [UInt32] {
        switch self {
        case .spring: return [0xEBCFDB, 0xDDB5C9, 0xC995B0]
        case .summer: return [0xB4DDCF, 0x8BC6B0, 0x5EA88D]
        case .autumn: return [0xEBC09A, 0xD9996C, 0xB8714A]
        case .winter: return [0xCFDDEE, 0xAFC4DD, 0x8AA6C6]
        }
    }

    /// The color of the bottom of the screen, under the board.
    var ground: UIColor {
        switch self {
        case .spring: return UIColor(hex: 0xF4D9C8)
        case .summer: return UIColor(hex: 0xBFE3D3)
        case .autumn: return UIColor(hex: 0xEBC39C)
        case .winter: return UIColor(hex: 0xE3ECF6)
        }
    }
}

enum Backdrop {
    static func image(_ season: Season, size: CGSize) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 2
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let ctx = r.cgContext
            let w = size.width, h = size.height
            var rng = RNG(seed: UInt64(season.rawValue) * 31 + 5)
            func rand() -> CGFloat { CGFloat(rng.next() % 10000) / 10000 }

            // Sky.
            let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [UIColor(hex: season.sky.0).cgColor, UIColor(hex: season.sky.1).cgColor] as CFArray,
                                 locations: [0, 1])!
            ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: h * 0.42), options: [.drawsAfterEndLocation])

            // Sun or moon.
            switch season {
            case .autumn:
                glowDisc(ctx, at: CGPoint(x: w * 0.24, y: h * 0.14), r: w * 0.13, color: UIColor(hex: 0xFFF6DA), glow: UIColor(hex: 0xFFE3A8))
            case .winter:
                glowDisc(ctx, at: CGPoint(x: w * 0.78, y: h * 0.12), r: w * 0.08, color: UIColor(hex: 0xFFFFFF), glow: UIColor(hex: 0xEAF3FF))
            case .spring:
                glowDisc(ctx, at: CGPoint(x: w * 0.22, y: h * 0.12), r: w * 0.09, color: UIColor(hex: 0xFFF1E8), glow: UIColor(hex: 0xFFD9E2))
            case .summer:
                glowDisc(ctx, at: CGPoint(x: w * 0.8, y: h * 0.1), r: w * 0.09, color: UIColor(hex: 0xFFFBE6), glow: UIColor(hex: 0xFFF3B8))
            }

            // Clouds: soft white ovals.
            for i in 0..<4 {
                let cx = w * (0.1 + 0.28 * CGFloat(i) + rand() * 0.1)
                let cy = h * (0.06 + rand() * 0.12)
                cloud(ctx, at: CGPoint(x: cx, y: cy), w: w * (0.22 + rand() * 0.12))
            }

            // Three layers of mountains, far to near, each fading into mist at its foot.
            let bases: [CGFloat] = [0.30, 0.35, 0.40]
            for (i, hex) in season.hills.enumerated() {
                let base = h * bases[i]
                let peak = h * (0.08 + 0.02 * CGFloat(i))
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: h))
                let steps = 60
                let p1 = rand() * 6, p2 = rand() * 6
                for s in 0...steps {
                    let x = w * CGFloat(s) / CGFloat(steps)
                    let t = CGFloat(s) / CGFloat(steps)
                    let ridge = 0.55 * sin(t * (3.0 + CGFloat(i)) + p1) + 0.3 * sin(t * (7.3 + CGFloat(i) * 2) + p2) + 0.15 * sin(t * 17 + p1 * 2)
                    path.addLine(to: CGPoint(x: x, y: base - peak * (0.5 + 0.5 * ridge)))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.close()
                ctx.saveGState()
                ctx.addPath(path.cgPath); ctx.clip()
                let c = UIColor(hex: hex)
                let fill = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [c.cgColor, c.withAlphaComponent(0.25).cgColor] as CFArray, locations: [0, 1])!
                ctx.drawLinearGradient(fill, start: CGPoint(x: 0, y: base - peak), end: CGPoint(x: 0, y: base + h * 0.06), options: [.drawsAfterEndLocation])
                if season == .winter && i < 2 {
                    // Snow on the peaks.
                    ctx.setFillColor(UIColor(white: 1, alpha: 0.7).cgColor)
                    ctx.fill(CGRect(x: 0, y: 0, width: w, height: base - peak * 0.75))
                }
                ctx.restoreGState()
                // Mist band.
                let mist = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [UIColor(hex: season.sky.1, alpha: 0).cgColor, UIColor(hex: season.sky.1, alpha: 0.7).cgColor, UIColor(hex: season.sky.1, alpha: 0).cgColor] as CFArray,
                                      locations: [0, 0.5, 1])!
                ctx.drawLinearGradient(mist, start: CGPoint(x: 0, y: base - h * 0.03), end: CGPoint(x: 0, y: base + h * 0.04), options: [])
            }

            // The ground under the board.
            let groundTop = h * 0.42
            let g = season.ground
            let ground = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: [g.withAlphaComponent(0).cgColor, g.cgColor, g.cgColor] as CFArray, locations: [0, 0.12, 1])!
            ctx.drawLinearGradient(ground, start: CGPoint(x: 0, y: groundTop - h * 0.04), end: CGPoint(x: 0, y: h), options: [])

            // Season details.
            switch season {
            case .spring:
                branch(ctx, from: CGPoint(x: w * 1.02, y: h * 0.03), size: w, flip: true, blossom: UIColor(hex: 0xFFB7CB), center: UIColor(hex: 0xE8507A), seed: 3)
            case .summer:
                for i in 0..<5 {
                    let x = w * (0.06 + 0.22 * CGFloat(i) + rand() * 0.06)
                    lotusPad(ctx, at: CGPoint(x: x, y: h * (0.405 + rand() * 0.02)), r: w * (0.06 + rand() * 0.03))
                }
                lotus(ctx, at: CGPoint(x: w * 0.12, y: h * 0.395), r: w * 0.05)
                lotus(ctx, at: CGPoint(x: w * 0.9, y: h * 0.4), r: w * 0.04)
                willow(ctx, w: w, h: h)
            case .autumn:
                geese(ctx, at: CGPoint(x: w * 0.62, y: h * 0.1), s: w * 0.025)
                maple(ctx, w: w, h: h, rand: rand)
            case .winter:
                branch(ctx, from: CGPoint(x: -w * 0.02, y: h * 0.03), size: w, flip: false, blossom: UIColor(hex: 0xE8344A), center: UIColor(hex: 0xFFE07A), seed: 7)
                lantern(ctx, at: CGPoint(x: w * 0.86, y: h * 0.0), length: h * 0.07, r: w * 0.065)
                lantern(ctx, at: CGPoint(x: w * 0.72, y: h * 0.0), length: h * 0.035, r: w * 0.05)
            }
        }
    }

    private static func glowDisc(_ ctx: CGContext, at c: CGPoint, r: CGFloat, color: UIColor, glow: UIColor) {
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [glow.withAlphaComponent(0.8).cgColor, glow.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: r, endCenter: c, endRadius: r * 2.6, options: [])
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private static func cloud(_ ctx: CGContext, at c: CGPoint, w: CGFloat) {
        ctx.setFillColor(UIColor(white: 1, alpha: 0.55).cgColor)
        let h = w * 0.22
        ctx.fillEllipse(in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
        ctx.fillEllipse(in: CGRect(x: c.x - w * 0.25, y: c.y - h, width: w * 0.45, height: h * 1.3))
        ctx.fillEllipse(in: CGRect(x: c.x, y: c.y - h * 0.8, width: w * 0.35, height: h * 1.1))
    }

    /// A blossom branch reaching in from a top corner.
    private static func branch(_ ctx: CGContext, from start: CGPoint, size w: CGFloat, flip: Bool, blossom: UIColor, center: UIColor, seed: UInt64) {
        var rng = RNG(seed: seed)
        func rand() -> CGFloat { CGFloat(rng.next() % 10000) / 10000 }
        let dir: CGFloat = flip ? -1 : 1
        ctx.setStrokeColor(UIColor(hex: 0x4A2E2A).cgColor)
        ctx.setLineCap(.round)
        var flowers: [CGPoint] = []
        func limb(_ p: CGPoint, angle: CGFloat, length: CGFloat, width: CGFloat, depth: Int) {
            guard depth > 0 else { flowers.append(p); return }
            let end = CGPoint(x: p.x + cos(angle) * length * dir, y: p.y + sin(angle) * length)
            let mid = CGPoint(x: (p.x + end.x) / 2 + (rand() - 0.5) * length * 0.3, y: (p.y + end.y) / 2 + (rand() - 0.5) * length * 0.3)
            ctx.setLineWidth(width)
            ctx.move(to: p)
            ctx.addQuadCurve(to: end, control: mid)
            ctx.strokePath()
            flowers.append(mid)
            limb(end, angle: angle + (rand() - 0.3) * 0.7, length: length * 0.72, width: width * 0.65, depth: depth - 1)
            if depth > 1 {
                limb(mid, angle: angle + 0.6 + rand() * 0.5, length: length * 0.55, width: width * 0.55, depth: depth - 2)
            }
        }
        limb(start, angle: 0.35, length: w * 0.3, width: w * 0.03, depth: 4)
        for p in flowers {
            for _ in 0..<2 {
                let q = CGPoint(x: p.x + (rand() - 0.5) * w * 0.06, y: p.y + (rand() - 0.5) * w * 0.05)
                flower(ctx, at: q, r: w * (0.018 + rand() * 0.012), petal: blossom, center: center)
            }
        }
    }

    static func flower(_ ctx: CGContext, at c: CGPoint, r: CGFloat, petal: UIColor, center: UIColor) {
        ctx.setFillColor(petal.cgColor)
        for i in 0..<5 {
            let a = CGFloat(i) / 5 * .pi * 2
            let pc = CGPoint(x: c.x + cos(a) * r * 0.9, y: c.y + sin(a) * r * 0.9)
            ctx.fillEllipse(in: CGRect(x: pc.x - r * 0.62, y: pc.y - r * 0.62, width: r * 1.24, height: r * 1.24))
        }
        ctx.setFillColor(center.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - r * 0.35, y: c.y - r * 0.35, width: r * 0.7, height: r * 0.7))
    }

    private static func lotusPad(_ ctx: CGContext, at c: CGPoint, r: CGFloat) {
        ctx.setFillColor(UIColor(hex: 0x3E9A6A).cgColor)
        ctx.move(to: c)
        ctx.addArc(center: c, radius: r, startAngle: 0.25, endAngle: .pi * 2 - 0.25, clockwise: false)
        ctx.closePath()
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 1)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.setStrokeColor(UIColor(hex: 0x6CC08E).cgColor)
        ctx.setLineWidth(1.5)
        for i in 0..<6 {
            let a = 0.6 + CGFloat(i) / 6 * (.pi * 2 - 1.2)
            ctx.move(to: c)
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * r * 0.85, y: c.y + sin(a) * r * 0.85))
        }
        ctx.strokePath()
    }

    private static func lotus(_ ctx: CGContext, at c: CGPoint, r: CGFloat) {
        let petals: [(CGFloat, UInt32)] = [(-0.9, 0xF7A8C0), (0.9, 0xF7A8C0), (-0.45, 0xF58BAC), (0.45, 0xF58BAC), (0, 0xFFC4D6)]
        for (a, hex) in petals {
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: a)
            let p = UIBezierPath()
            p.move(to: .zero)
            p.addQuadCurve(to: CGPoint(x: 0, y: -r * 1.4), controlPoint: CGPoint(x: r * 0.7, y: -r * 0.7))
            p.addQuadCurve(to: .zero, controlPoint: CGPoint(x: -r * 0.7, y: -r * 0.7))
            ctx.setFillColor(UIColor(hex: hex).cgColor)
            ctx.addPath(p.cgPath); ctx.fillPath()
            ctx.restoreGState()
        }
    }

    private static func willow(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        ctx.setStrokeColor(UIColor(hex: 0x6FAF6A, alpha: 0.8).cgColor)
        ctx.setLineWidth(2)
        for i in 0..<9 {
            let x = w * (0.66 + CGFloat(i) * 0.045)
            ctx.move(to: CGPoint(x: x, y: -5))
            ctx.addQuadCurve(to: CGPoint(x: x - w * 0.03, y: h * (0.12 + CGFloat(i % 3) * 0.03)), control: CGPoint(x: x + w * 0.03, y: h * 0.06))
        }
        ctx.strokePath()
        ctx.setFillColor(UIColor(hex: 0x86C47A, alpha: 0.85).cgColor)
        for i in 0..<9 {
            let x = w * (0.66 + CGFloat(i) * 0.045)
            for j in 0..<6 {
                let t = CGFloat(j) / 6
                let y = h * (0.02 + t * (0.1 + CGFloat(i % 3) * 0.03))
                ctx.fillEllipse(in: CGRect(x: x + sin(t * 3) * w * 0.012 - 3, y: y, width: 6, height: 10))
            }
        }
    }

    private static func geese(_ ctx: CGContext, at c: CGPoint, s: CGFloat) {
        ctx.setStrokeColor(UIColor(hex: 0x7A5A48, alpha: 0.7).cgColor)
        ctx.setLineWidth(2)
        ctx.setLineCap(.round)
        let spots: [(CGFloat, CGFloat)] = [(0, 0), (-1.6, 1), (1.6, 1), (-3.2, 2), (3.2, 2)]
        for (dx, dy) in spots {
            let p = CGPoint(x: c.x + dx * s * 1.6, y: c.y + dy * s * 1.2)
            ctx.move(to: CGPoint(x: p.x - s, y: p.y - s * 0.3))
            ctx.addQuadCurve(to: p, control: CGPoint(x: p.x - s * 0.5, y: p.y - s * 0.6))
            ctx.addQuadCurve(to: CGPoint(x: p.x + s, y: p.y - s * 0.3), control: CGPoint(x: p.x + s * 0.5, y: p.y - s * 0.6))
        }
        ctx.strokePath()
    }

    private static func maple(_ ctx: CGContext, w: CGFloat, h: CGFloat, rand: () -> CGFloat) {
        // A maple tree crown at the top right.
        let colors: [UInt32] = [0xE0502E, 0xF07A2A, 0xD93A2B, 0xF2A13A]
        ctx.setStrokeColor(UIColor(hex: 0x4A2E2A).cgColor)
        ctx.setLineWidth(w * 0.02)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: w * 1.02, y: h * 0.02))
        ctx.addQuadCurve(to: CGPoint(x: w * 0.7, y: h * 0.09), control: CGPoint(x: w * 0.86, y: h * 0.1))
        ctx.strokePath()
        for _ in 0..<60 {
            let x = w * (0.66 + rand() * 0.38)
            let y = h * (rand() * 0.14)
            let r = w * (0.02 + rand() * 0.02)
            ctx.setFillColor(UIColor(hex: colors[Int(rand() * 3.99)], alpha: 0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }

    private static func lantern(_ ctx: CGContext, at top: CGPoint, length: CGFloat, r: CGFloat) {
        ctx.setStrokeColor(UIColor(hex: 0x7A2A1A).cgColor)
        ctx.setLineWidth(2)
        ctx.move(to: top)
        ctx.addLine(to: CGPoint(x: top.x, y: top.y + length))
        ctx.strokePath()
        let c = CGPoint(x: top.x, y: top.y + length + r * 0.9)
        let body = CGRect(x: c.x - r, y: c.y - r * 0.85, width: r * 2, height: r * 1.7)
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor(hex: 0xFF5A3A).cgColor, UIColor(hex: 0xC8161E).cgColor] as CFArray, locations: [0, 1])!
        ctx.saveGState()
        ctx.addEllipse(in: body); ctx.clip()
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endCenter: c, endRadius: r * 1.2, options: [.drawsAfterEndLocation])
        ctx.setStrokeColor(UIColor(hex: 0x9A1018, alpha: 0.6).cgColor)
        ctx.setLineWidth(1.2)
        for i in -2...2 {
            let x = c.x + CGFloat(i) * r * 0.42
            ctx.move(to: CGPoint(x: x, y: body.minY))
            ctx.addQuadCurve(to: CGPoint(x: x, y: body.maxY), control: CGPoint(x: c.x + CGFloat(i) * r * 0.7, y: c.y))
        }
        ctx.strokePath()
        ctx.restoreGState()
        ctx.setFillColor(UIColor(hex: 0xE8B030).cgColor)
        ctx.fill(CGRect(x: c.x - r * 0.45, y: body.minY - r * 0.12, width: r * 0.9, height: r * 0.18))
        ctx.fill(CGRect(x: c.x - r * 0.45, y: body.maxY - r * 0.06, width: r * 0.9, height: r * 0.18))
        // Tassel.
        ctx.setStrokeColor(UIColor(hex: 0xE8B030).cgColor)
        ctx.setLineWidth(1.5)
        for i in -2...2 {
            ctx.move(to: CGPoint(x: c.x + CGFloat(i) * 1.5, y: body.maxY + r * 0.1))
            ctx.addLine(to: CGPoint(x: c.x + CGFloat(i) * 2.5, y: body.maxY + r * 0.7))
        }
        ctx.strokePath()
        // 福 on the lantern.
        let s = NSAttributedString(string: "福", attributes: [
            .font: UIFont.systemFont(ofSize: r * 0.9, weight: .heavy),
            .foregroundColor: UIColor(hex: 0xFFD45A),
        ])
        let sz = s.size()
        s.draw(at: CGPoint(x: c.x - sz.width / 2, y: c.y - sz.height / 2))
    }

    // MARK: - Particles

    static func particles(_ season: Season, size: CGSize) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particlePositionRange = CGVector(dx: size.width * 1.1, dy: 0)
        e.position = CGPoint(x: size.width / 2, y: size.height + 20)
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = 0.5
        e.particleLifetime = 14
        e.particleAlpha = 0.9
        e.particleAlphaRange = 0.1
        e.particleRotationRange = .pi * 2
        e.particleRotationSpeed = 0.8
        switch season {
        case .spring:
            e.particleTexture = petalTexture(UIColor(hex: 0xFFB7CB))
            e.particleBirthRate = 1.4
            e.particleSpeed = 50; e.particleSpeedRange = 20
            e.xAcceleration = 6; e.yAcceleration = -4
            e.particleScale = 0.5; e.particleScaleRange = 0.2
        case .summer:
            e.particleTexture = PieceArt.dot
            e.particleColor = UIColor(hex: 0xFFF6A8)
            e.particleColorBlendFactor = 1
            e.particleBirthRate = 1.2
            e.position = CGPoint(x: size.width / 2, y: size.height * 0.6)
            e.particlePositionRange = CGVector(dx: size.width, dy: size.height * 0.4)
            e.emissionAngleRange = .pi * 2
            e.particleSpeed = 12; e.particleSpeedRange = 8
            e.particleLifetime = 6
            e.particleAlpha = 0; e.particleAlphaSpeed = 0.3
            e.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.9, 0], times: [0, 0.5, 1])
            e.particleScale = 0.5; e.particleScaleRange = 0.3
            e.particleBlendMode = .add
        case .autumn:
            e.particleTexture = leafTexture()
            e.particleColorBlendFactor = 1
            e.particleColorSequence = nil
            e.particleColor = UIColor(hex: 0xE8562A)
            e.particleColorRedRange = 0.1; e.particleColorGreenRange = 0.25
            e.particleBirthRate = 1.0
            e.particleSpeed = 55; e.particleSpeedRange = 20
            e.xAcceleration = -8; e.yAcceleration = -3
            e.particleScale = 0.45; e.particleScaleRange = 0.2
        case .winter:
            e.particleTexture = PieceArt.dot
            e.particleColor = .white
            e.particleColorBlendFactor = 1
            e.particleBirthRate = 5
            e.particleSpeed = 40; e.particleSpeedRange = 20
            e.xAcceleration = 4
            e.particleScale = 0.35; e.particleScaleRange = 0.25
            e.particleRotationSpeed = 0
        }
        e.advanceSimulationTime(14)
        return e
    }

    private static func petalTexture(_ color: UIColor) -> SKTexture {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let img = UIGraphicsImageRenderer(size: CGSize(width: 28, height: 22), format: f).image { r in
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 2, y: 11))
            p.addQuadCurve(to: CGPoint(x: 26, y: 8), controlPoint: CGPoint(x: 12, y: -2))
            p.addLine(to: CGPoint(x: 22, y: 12))
            p.addLine(to: CGPoint(x: 26, y: 15))
            p.addQuadCurve(to: CGPoint(x: 2, y: 11), controlPoint: CGPoint(x: 12, y: 24))
            r.cgContext.setFillColor(color.cgColor)
            r.cgContext.addPath(p.cgPath); r.cgContext.fillPath()
        }
        return SKTexture(image: img)
    }

    private static func leafTexture() -> SKTexture {
        let img = UIImage(systemName: "leaf.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .bold))!
            .withTintColor(.white, renderingMode: .alwaysOriginal).flattened()
        return SKTexture(image: img)
    }
}

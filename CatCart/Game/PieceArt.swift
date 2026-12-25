import SpriteKit
import UIKit

// Draws every piece once, at launch, into textures. No image files: each gem is
// a system symbol filled like a glossy candy, with a thick dark outline so its
// shape reads even to tired eyes. Color and shape both differ between gems, so
// they can be told apart without seeing color.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

extension Gem {
    var symbol: String {
        switch self {
        case .red: return "heart.fill"
        case .blue: return "fish.fill"
        case .yellow: return "star.fill"
        case .green: return "leaf.fill"
        case .purple: return "pawprint.fill"
        }
    }

    /// Light, base, and outline colors.
    var palette: (light: UIColor, base: UIColor, dark: UIColor, outline: UIColor) {
        switch self {
        case .red: return (UIColor(hex: 0xFF9AA0), UIColor(hex: 0xF03A48), UIColor(hex: 0xC41F32), UIColor(hex: 0x7A0E1E))
        case .blue: return (UIColor(hex: 0x9AD2FF), UIColor(hex: 0x2B8CF2), UIColor(hex: 0x1A62C9), UIColor(hex: 0x0B3470))
        case .yellow: return (UIColor(hex: 0xFFF0A0), UIColor(hex: 0xFFC61E), UIColor(hex: 0xF29A00), UIColor(hex: 0x8A4B00))
        case .green: return (UIColor(hex: 0xB0F09A), UIColor(hex: 0x39C25E), UIColor(hex: 0x1E9444), UIColor(hex: 0x0D5A26))
        case .purple: return (UIColor(hex: 0xDCC0FF), UIColor(hex: 0xA063F2), UIColor(hex: 0x7838D6), UIColor(hex: 0x3E1880))
        }
    }

    /// Name for the goal card and the voice.
    var name: String {
        switch self {
        case .red: return tr("红心", "紅心", "hearts")
        case .blue: return tr("小鱼", "小魚", "fish")
        case .yellow: return tr("星星", "星星", "stars")
        case .green: return tr("叶子", "葉子", "leaves")
        case .purple: return tr("爪印", "爪印", "paws")
        }
    }
}

extension UIImage {
    /// Redraws a tinted symbol into plain pixels. SpriteKit and SceneKit ignore
    /// a symbol's tint and draw it black otherwise.
    func flattened() -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in draw(at: .zero) }
    }
}

enum PieceArt {
    /// Pixels per point for the textures.
    static let scale: CGFloat = 3
    private static var cache: [String: SKTexture] = [:]

    static func texture(for kind: Kind, size: CGFloat) -> SKTexture {
        let key = "\(kind)-\(Int(size))"
        if let t = cache[key] { return t }
        let img: UIImage
        switch kind {
        case let .gem(g, s): img = gemImage(g, special: s, size: size)
        case .rainbow: img = rainbowImage(size: size)
        case let .box(hp): img = boxImage(hp: hp, size: size)
        }
        let t = SKTexture(image: img)
        t.filteringMode = .linear
        cache[key] = t
        return t
    }

    static func image(for kind: Kind, size: CGFloat) -> UIImage {
        switch kind {
        case let .gem(g, s): return gemImage(g, special: s, size: size)
        case .rainbow: return rainbowImage(size: size)
        case let .box(hp): return boxImage(hp: hp, size: size)
        }
    }

    private static func renderer(_ size: CGFloat) -> UIGraphicsImageRenderer {
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale
        f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: f)
    }

    /// The symbol as a white mask, fitted into `box` and centered in a square of `size`.
    private static func symbolMask(_ name: String, size: CGFloat, box: CGFloat) -> CGImage? {
        let config = UIImage.SymbolConfiguration(pointSize: box, weight: .black)
        guard let sym = UIImage(systemName: name, withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal) else { return nil }
        let aspect = sym.size.width / sym.size.height
        let w = aspect >= 1 ? box : box * aspect
        let h = aspect >= 1 ? box / aspect : box
        let img = renderer(size).image { _ in
            sym.draw(in: CGRect(x: (size - w) / 2, y: (size - h) / 2 + size * 0.01, width: w, height: h))
        }
        return img.cgImage
    }

    /// Draws a mask filled like a candy: drop shadow, thick outline, gradient, gloss.
    private static func candy(_ ctx: CGContext, mask: CGImage, size: CGFloat,
                              light: UIColor, base: UIColor, dark: UIColor, outline: UIColor,
                              stroke: CGFloat) {
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        // Masks in UIKit's flipped context: draw through a helper that flips.
        func drawMask(_ color: UIColor, offset: CGPoint) {
            ctx.saveGState()
            ctx.translateBy(x: offset.x, y: size + offset.y)
            ctx.scaleBy(x: 1, y: -1)
            ctx.clip(to: rect, mask: mask)
            ctx.setFillColor(color.cgColor)
            ctx.fill(rect)
            ctx.restoreGState()
        }
        // Soft drop shadow under the piece.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: size * 0.035), blur: size * 0.05,
                      color: UIColor(white: 0, alpha: 0.35).cgColor)
        drawMask(outline, offset: CGPoint(x: 0, y: size * 0.02))
        ctx.restoreGState()
        // Outline: the mask in the dark color, stamped in a ring.
        let steps = 20
        for i in 0..<steps {
            let a = CGFloat(i) / CGFloat(steps) * .pi * 2
            drawMask(outline, offset: CGPoint(x: cos(a) * stroke, y: sin(a) * stroke))
        }
        // Fill: a top-to-bottom gradient, then gloss, all inside the mask.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: size)
        ctx.scaleBy(x: 1, y: -1)
        ctx.clip(to: rect, mask: mask)
        ctx.scaleBy(x: 1, y: -1)
        ctx.translateBy(x: 0, y: -size)
        let colors = [light.cgColor, base.cgColor, dark.cgColor] as CFArray
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: size * 0.4, y: size * 0.12),
                               end: CGPoint(x: size * 0.6, y: size * 0.9), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        // Gloss: a soft white oval up and to the left.
        let gloss = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor(white: 1, alpha: 0.85).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray,
                               locations: [0, 1])!
        ctx.saveGState()
        ctx.translateBy(x: size * 0.36, y: size * 0.30)
        ctx.scaleBy(x: 1.4, y: 0.85)
        ctx.drawRadialGradient(gloss, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: size * 0.2, options: [])
        ctx.restoreGState()
        // A little rim light along the bottom.
        let rim = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                             colors: [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0.25).cgColor] as CFArray,
                             locations: [0.6, 1])!
        ctx.drawLinearGradient(rim, start: CGPoint(x: 0, y: size * 0.5), end: CGPoint(x: 0, y: size * 0.85), options: [])
        ctx.restoreGState()
    }

    static func gemImage(_ g: Gem, special: Special, size: CGFloat) -> UIImage {
        let p = g.palette
        let boxSize = size * (g == .blue ? 0.80 : 0.72)
        guard let mask = symbolMask(g.symbol, size: size, box: boxSize) else { return UIImage() }
        return renderer(size).image { r in
            let ctx = r.cgContext
            if special == .bomb {
                // A warm glow behind a bomb.
                let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [UIColor(hex: 0xFFF3B0, alpha: 0.95).cgColor, UIColor(hex: 0xFFB300, alpha: 0).cgColor] as CFArray,
                                      locations: [0.2, 1])!
                ctx.drawRadialGradient(glow, startCenter: CGPoint(x: size / 2, y: size / 2), startRadius: 0,
                                       endCenter: CGPoint(x: size / 2, y: size / 2), endRadius: size * 0.52, options: [])
            }
            candy(ctx, mask: mask, size: size, light: p.light, base: p.base, dark: p.dark, outline: p.outline, stroke: size * 0.04)
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            if special == .lineH || special == .lineV {
                // White stripes inside the shape, and arrows pointing the way it clears.
                ctx.saveGState()
                ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
                ctx.clip(to: rect, mask: mask)
                ctx.scaleBy(x: 1, y: -1); ctx.translateBy(x: 0, y: -size)
                ctx.setFillColor(UIColor(white: 1, alpha: 0.82).cgColor)
                let band = size * 0.075
                for i in -2...2 {
                    let o = size / 2 + CGFloat(i) * band * 2.2 - band / 2
                    if special == .lineH {
                        ctx.fill(CGRect(x: 0, y: o, width: size, height: band))
                    } else {
                        ctx.fill(CGRect(x: o, y: 0, width: band, height: size))
                    }
                }
                ctx.restoreGState()
                arrows(ctx, size: size, horizontal: special == .lineH, outline: p.outline)
            }
            if special == .bomb {
                sparkle(ctx, at: CGPoint(x: size * 0.5, y: size * 0.52), r: size * 0.13)
                sparkle(ctx, at: CGPoint(x: size * 0.78, y: size * 0.2), r: size * 0.08)
                sparkle(ctx, at: CGPoint(x: size * 0.2, y: size * 0.8), r: size * 0.06)
            }
        }
    }

    private static func arrows(_ ctx: CGContext, size: CGFloat, horizontal: Bool, outline: UIColor) {
        let s = size * 0.11
        let m = size * 0.03
        let tips: [(CGPoint, CGFloat)] = horizontal
            ? [(CGPoint(x: m, y: size / 2), .pi), (CGPoint(x: size - m, y: size / 2), 0)]
            : [(CGPoint(x: size / 2, y: m), -.pi / 2), (CGPoint(x: size / 2, y: size - m), .pi / 2)]
        for (tip, angle) in tips {
            ctx.saveGState()
            ctx.translateBy(x: tip.x, y: tip.y)
            ctx.rotate(by: angle)
            let path = UIBezierPath()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: -s, y: -s * 0.8))
            path.addLine(to: CGPoint(x: -s, y: s * 0.8))
            path.close()
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(outline.cgColor)
            ctx.setLineWidth(size * 0.03)
            ctx.addPath(path.cgPath); ctx.strokePath()
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.addPath(path.cgPath); ctx.fillPath()
            ctx.restoreGState()
        }
    }

    /// A four-point twinkle.
    static func sparkle(_ ctx: CGContext, at c: CGPoint, r: CGFloat, color: UIColor = .white) {
        let path = UIBezierPath()
        let k = r * 0.22
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), controlPoint: CGPoint(x: c.x + k, y: c.y - k))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), controlPoint: CGPoint(x: c.x + k, y: c.y + k))
        path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), controlPoint: CGPoint(x: c.x - k, y: c.y + k))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), controlPoint: CGPoint(x: c.x - k, y: c.y - k))
        ctx.setFillColor(color.cgColor)
        ctx.addPath(path.cgPath)
        ctx.fillPath()
    }

    /// The paw ball: a rainbow ball with a white paw on it.
    static func rainbowImage(size: CGFloat) -> UIImage {
        renderer(size).image { r in
            let ctx = r.cgContext
            let c = CGPoint(x: size / 2, y: size / 2)
            let rad = size * 0.4
            ctx.setShadow(offset: CGSize(width: 0, height: size * 0.035), blur: size * 0.05, color: UIColor(white: 0, alpha: 0.35).cgColor)
            ctx.setFillColor(UIColor(hex: 0x3A2160).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - rad - size * 0.04, y: c.y - rad - size * 0.04, width: (rad + size * 0.04) * 2, height: (rad + size * 0.04) * 2))
            ctx.setShadow(offset: .zero, blur: 0)
            let hues: [UInt32] = [0xF03A48, 0xFF9A1E, 0xFFD21E, 0x39C25E, 0x2B8CF2, 0xA063F2]
            for (i, h) in hues.enumerated() {
                let a0 = CGFloat(i) / 6 * .pi * 2 - .pi / 2
                let a1 = CGFloat(i + 1) / 6 * .pi * 2 - .pi / 2
                ctx.move(to: c)
                ctx.addArc(center: c, radius: rad, startAngle: a0, endAngle: a1, clockwise: false)
                ctx.closePath()
                ctx.setFillColor(UIColor(hex: h).cgColor)
                ctx.fillPath()
            }
            // Shine.
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2))
            ctx.clip()
            let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [UIColor(white: 1, alpha: 0.55).cgColor, UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.25).cgColor] as CFArray,
                                   locations: [0, 0.5, 1])!
            ctx.drawLinearGradient(shade, start: CGPoint(x: c.x, y: c.y - rad), end: CGPoint(x: c.x, y: c.y + rad), options: [])
            ctx.restoreGState()
            // White disc and paw.
            ctx.setFillColor(UIColor.white.cgColor)
            let d = rad * 1.05
            ctx.fillEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
            if let paw = UIImage(systemName: "pawprint.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: rad * 0.7, weight: .black))?
                .withTintColor(UIColor(hex: 0x6A3FC0), renderingMode: .alwaysOriginal) {
                let w = rad * 0.72
                let h = w * paw.size.height / paw.size.width
                paw.draw(in: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h))
            }
            sparkle(ctx, at: CGPoint(x: c.x - rad * 0.55, y: c.y - rad * 0.6), r: size * 0.07)
        }
    }

    /// A cardboard box, taped shut. Two hits: taped twice and darker.
    static func boxImage(hp: Int, size: CGFloat) -> UIImage {
        renderer(size).image { r in
            let ctx = r.cgContext
            let inset = size * 0.08
            let rect = CGRect(x: inset, y: inset * 1.2, width: size - inset * 2, height: size - inset * 2.2)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.08)
            ctx.setShadow(offset: CGSize(width: 0, height: size * 0.03), blur: size * 0.04, color: UIColor(white: 0, alpha: 0.35).cgColor)
            ctx.setFillColor(UIColor(hex: hp > 1 ? 0xB07A45 : 0xD9A66B).cgColor)
            ctx.addPath(path.cgPath); ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0)
            // Top flap line and shading.
            ctx.saveGState()
            ctx.addPath(path.cgPath); ctx.clip()
            ctx.setFillColor(UIColor(hex: hp > 1 ? 0xC48C55 : 0xE8BC82).cgColor)
            ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.3))
            ctx.setStrokeColor(UIColor(hex: 0x8A5A2B, alpha: 0.6).cgColor)
            ctx.setLineWidth(size * 0.015)
            ctx.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.3))
            ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.3))
            ctx.strokePath()
            // Tape down the middle (and across, on a tough box).
            ctx.setFillColor(UIColor(hex: 0xF4E3C1, alpha: 0.9).cgColor)
            ctx.fill(CGRect(x: rect.midX - size * 0.07, y: rect.minY, width: size * 0.14, height: rect.height))
            if hp > 1 {
                ctx.fill(CGRect(x: rect.minX, y: rect.midY + size * 0.05, width: rect.width, height: size * 0.12))
            }
            ctx.restoreGState()
            ctx.setStrokeColor(UIColor(hex: 0x6B4220).cgColor)
            ctx.setLineWidth(size * 0.035)
            ctx.addPath(path.cgPath); ctx.strokePath()
            // Two little ears peeking over the top: a cat inside.
            ctx.setFillColor(UIColor(hex: 0x8C8F99).cgColor)
            for side: CGFloat in [-1, 1] {
                let ex = rect.midX + side * size * 0.2
                let ear = UIBezierPath()
                ear.move(to: CGPoint(x: ex - size * 0.08, y: rect.minY + size * 0.01))
                ear.addLine(to: CGPoint(x: ex + side * size * 0.02, y: rect.minY - size * 0.07))
                ear.addLine(to: CGPoint(x: ex + size * 0.08, y: rect.minY + size * 0.01))
                ear.close()
                ctx.addPath(ear.cgPath); ctx.fillPath()
            }
        }
    }

    /// Ice over a cell. Thicker and whiter with two layers.
    static func iceTexture(layers: Int, size: CGFloat) -> SKTexture {
        let key = "ice-\(layers)-\(Int(size))"
        if let t = cache[key] { return t }
        let t = SKTexture(image: iceImage(layers: layers, size: size))
        cache[key] = t
        return t
    }

    static func iceImage(layers: Int, size: CGFloat) -> UIImage {
        renderer(size).image { r in
            let ctx = r.cgContext
            let rect = CGRect(x: size * 0.03, y: size * 0.03, width: size * 0.94, height: size * 0.94)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.16)
            let a: CGFloat = layers > 1 ? 0.85 : 0.6
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor(hex: 0xE8F8FF, alpha: a).cgColor, UIColor(hex: 0x8FD3F5, alpha: a).cgColor] as CFArray,
                                  locations: [0, 1])!
            ctx.saveGState()
            ctx.addPath(path.cgPath); ctx.clip()
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size, y: size), options: [])
            // Frost streaks.
            ctx.setStrokeColor(UIColor(white: 1, alpha: 0.9).cgColor)
            ctx.setLineWidth(size * 0.04)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: size * 0.15, y: size * 0.35)); ctx.addLine(to: CGPoint(x: size * 0.35, y: size * 0.15))
            ctx.move(to: CGPoint(x: size * 0.15, y: size * 0.55)); ctx.addLine(to: CGPoint(x: size * 0.55, y: size * 0.15))
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(UIColor(hex: 0x3E9ED6).cgColor)
            ctx.setLineWidth(size * (layers > 1 ? 0.06 : 0.04))
            ctx.addPath(path.cgPath); ctx.strokePath()
            if layers > 1 {
                ctx.setStrokeColor(UIColor(white: 1, alpha: 0.9).cgColor)
                ctx.setLineWidth(size * 0.025)
                let inner = UIBezierPath(roundedRect: rect.insetBy(dx: size * 0.1, dy: size * 0.1), cornerRadius: size * 0.1)
                ctx.addPath(inner.cgPath); ctx.strokePath()
            }
        }
    }

    static func goalImage(_ k: GoalKind, size: CGFloat) -> UIImage {
        switch k {
        case let .gem(g): return gemImage(g, special: .none, size: size)
        case .ice: return iceImage(layers: 1, size: size)
        case .box: return boxImage(hp: 1, size: size)
        }
    }

    /// The board: a cream tray with soft checker cells.
    static func boardImage(cols: Int, rows: Int, tile: CGFloat) -> UIImage {
        let pad = tile * 0.16
        let w = CGFloat(cols) * tile + pad * 2
        let h = CGFloat(rows) * tile + pad * 2
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { r in
            let ctx = r.cgContext
            let outer = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: tile * 0.36)
            // Gold-brown frame.
            ctx.setFillColor(UIColor(hex: 0xC98A3D).cgColor)
            ctx.addPath(outer.cgPath); ctx.fillPath()
            let innerRect = CGRect(x: pad * 0.35, y: pad * 0.35, width: w - pad * 0.7, height: h - pad * 0.7)
            let inner = UIBezierPath(roundedRect: innerRect, cornerRadius: tile * 0.3)
            ctx.setFillColor(UIColor(hex: 0xFFF6E6).cgColor)
            ctx.addPath(inner.cgPath); ctx.fillPath()
            for c in 0..<cols {
                for rr in 0..<rows {
                    let cell = CGRect(x: pad + CGFloat(c) * tile, y: pad + CGFloat(rr) * tile, width: tile, height: tile)
                    let path = UIBezierPath(roundedRect: cell.insetBy(dx: tile * 0.03, dy: tile * 0.03), cornerRadius: tile * 0.16)
                    ctx.setFillColor(UIColor(hex: (c + rr) % 2 == 0 ? 0xF6E6CC : 0xFBF0DC).cgColor)
                    ctx.addPath(path.cgPath); ctx.fillPath()
                }
            }
            // Inner shadow along the top edge of the tray.
            ctx.saveGState()
            ctx.addPath(inner.cgPath); ctx.clip()
            let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [UIColor(hex: 0x8A5A20, alpha: 0.18).cgColor, UIColor(hex: 0x8A5A20, alpha: 0).cgColor] as CFArray,
                                   locations: [0, 1])!
            ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: innerRect.minY), end: CGPoint(x: 0, y: innerRect.minY + tile * 0.3), options: [])
            ctx.restoreGState()
        }
    }

    /// Soft round dot for particles.
    static let dot: SKTexture = {
        let img = renderer(32).image { r in
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor.white.cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
            r.cgContext.drawRadialGradient(grad, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                           endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        }
        return SKTexture(image: img)
    }()

    static let star: SKTexture = {
        let img = renderer(48).image { r in sparkle(r.cgContext, at: CGPoint(x: 24, y: 24), r: 22) }
        return SKTexture(image: img)
    }()

    /// The hint hand: white with a brown outline, so it shows on any piece.
    static let hand: SKTexture = {
        let size: CGFloat = 90
        guard let mask = symbolMask("hand.point.up.left.fill", size: size, box: size * 0.8) else { return SKTexture() }
        let img = renderer(size).image { r in
            candy(r.cgContext, mask: mask, size: size, light: .white, base: .white, dark: UIColor(hex: 0xF3E6D6),
                  outline: UIColor(hex: 0x6B3A1F), stroke: size * 0.045)
        }
        return SKTexture(image: img)
    }()

    static let heart: SKTexture = {
        let config = UIImage.SymbolConfiguration(pointSize: 40, weight: .bold)
        let img = UIImage(systemName: "heart.fill", withConfiguration: config)!.withTintColor(UIColor(hex: 0xFF5A7A), renderingMode: .alwaysOriginal).flattened()
        return SKTexture(image: img)
    }()
}

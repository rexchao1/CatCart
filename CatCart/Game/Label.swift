import SpriteKit
import UIKit

// Text for the SpriteKit layer, drawn with UIKit so it can have the rounded
// system font, a thick outline, and a soft shadow. Big and high-contrast on
// purpose: the player's eyes come first.

enum Label {
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .heavy) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if let d = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: size) }
        return base
    }

    static func image(_ text: String, size: CGFloat, color: UIColor, stroke: UIColor? = nil,
                      strokeWidth: CGFloat = 0.16, shadow: Bool = false, weight: UIFont.Weight = .heavy) -> UIImage {
        let f = font(size, weight)
        let attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: color]
        let s = NSAttributedString(string: text, attributes: attrs)
        let pad = size * (stroke != nil ? strokeWidth : 0) + (shadow ? size * 0.12 : 2)
        let ts = s.size()
        let canvas = CGSize(width: ceil(ts.width + pad * 2), height: ceil(ts.height + pad * 2))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        return UIGraphicsImageRenderer(size: canvas, format: fmt).image { r in
            let ctx = r.cgContext
            let origin = CGPoint(x: pad, y: pad)
            if shadow {
                ctx.setShadow(offset: CGSize(width: 0, height: size * 0.06), blur: size * 0.08, color: UIColor(white: 0, alpha: 0.3).cgColor)
            }
            if let stroke {
                // A fat outline: draw the text stroked, then filled on top.
                let outline = NSAttributedString(string: text, attributes: [
                    .font: f, .foregroundColor: stroke, .strokeColor: stroke,
                    .strokeWidth: strokeWidth * 100,
                ])
                ctx.setLineJoin(.round)
                outline.draw(at: origin)
                ctx.setShadow(offset: .zero, blur: 0)
            }
            s.draw(at: origin)
        }
    }

    static func node(_ text: String, size: CGFloat, color: UIColor, stroke: UIColor? = nil,
                     strokeWidth: CGFloat = 0.16, shadow: Bool = false, weight: UIFont.Weight = .heavy) -> SKSpriteNode {
        let img = image(text, size: size, color: color, stroke: stroke, strokeWidth: strokeWidth, shadow: shadow, weight: weight)
        let n = SKSpriteNode(texture: SKTexture(image: img))
        n.size = img.size
        return n
    }

    static func set(_ n: SKSpriteNode, _ text: String, size: CGFloat, color: UIColor, stroke: UIColor? = nil,
                    strokeWidth: CGFloat = 0.16, shadow: Bool = false) {
        let img = image(text, size: size, color: color, stroke: stroke, strokeWidth: strokeWidth, shadow: shadow)
        n.texture = SKTexture(image: img)
        n.size = img.size
    }

    /// Wraps text into lines that fit a width, for the tip ribbon.
    static func wrapped(_ text: String, size: CGFloat, color: UIColor, width: CGFloat) -> SKSpriteNode {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byWordWrapping
        p.alignment = .left
        p.lineSpacing = size * 0.15
        let s = NSAttributedString(string: text, attributes: [.font: font(size, .bold), .foregroundColor: color, .paragraphStyle: p])
        let bounds = s.boundingRect(with: CGSize(width: width, height: 400), options: [.usesLineFragmentOrigin], context: nil)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        let img = UIGraphicsImageRenderer(size: CGSize(width: width, height: ceil(bounds.height)), format: fmt).image { _ in
            s.draw(with: CGRect(x: 0, y: 0, width: width, height: bounds.height), options: [.usesLineFragmentOrigin], context: nil)
        }
        let n = SKSpriteNode(texture: SKTexture(image: img))
        n.size = img.size
        return n
    }

    /// A rounded panel as a texture: fill, optional border, soft shadow.
    static func panel(size: CGSize, radius: CGFloat, fill: UIColor, border: UIColor? = nil, borderWidth: CGFloat = 3,
                      shadow: Bool = true, gradient: UIColor? = nil) -> SKTexture {
        let pad: CGFloat = shadow ? 10 : 2
        let canvas = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 3
        let img = UIGraphicsImageRenderer(size: canvas, format: fmt).image { r in
            let ctx = r.cgContext
            let rect = CGRect(x: pad, y: pad, width: size.width, height: size.height)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
            if shadow {
                ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 8, color: UIColor(white: 0, alpha: 0.22).cgColor)
            }
            ctx.setFillColor(fill.cgColor)
            ctx.addPath(path.cgPath); ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0)
            if let gradient {
                ctx.saveGState()
                ctx.addPath(path.cgPath); ctx.clip()
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [gradient.cgColor, fill.cgColor] as CFArray, locations: [0, 1])!
                ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
                ctx.restoreGState()
            }
            if let border {
                ctx.setStrokeColor(border.cgColor)
                ctx.setLineWidth(borderWidth)
                let inner = UIBezierPath(roundedRect: rect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2), cornerRadius: radius - borderWidth / 2)
                ctx.addPath(inner.cgPath); ctx.strokePath()
            }
        }
        return SKTexture(image: img)
    }

    /// Number words for the voice, so "12" is read as a number in Chinese.
    static func spoken(_ n: Int) -> String { "\(n)" }
}

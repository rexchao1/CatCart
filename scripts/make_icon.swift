// The app icon: the lilac kitten's face, rendered from her real 3D model, on
// a lacquer-red tile with a gold ring and a few cherry blossoms. macOS only.
//
//   swift scripts/make_icon.swift
//
// Writes CatCart/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024 px).

import AppKit
import SceneKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let N: CGFloat = 1024

func color(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}

// 1. Render the kitten, close on her face, on a clear background.
let scene = SCNScene()
scene.background.contents = NSColor.clear
let src = try SCNScene(url: root.appendingPathComponent("CatCart/Models/cat_kitten.scn"), options: nil)
let kitten = src.rootNode.childNode(withName: "kitten", recursively: true)!
kitten.removeFromParentNode()
kitten.eulerAngles.y = .pi
scene.rootNode.addChildNode(kitten)
if let head = kitten.childNode(withName: "head", recursively: true) { head.eulerAngles.z += 0.12 }
let cam = SCNNode()
cam.camera = SCNCamera()
cam.camera!.fieldOfView = 24
cam.position = SCNVector3(0, 0.78, 2.6)
cam.look(at: SCNVector3(0, 0.66, 0))
scene.rootNode.addChildNode(cam)
func light(_ type: SCNLight.LightType, _ i: CGFloat, _ c: NSColor, _ e: SCNVector3) {
    let n = SCNNode(); n.light = SCNLight(); n.light!.type = type; n.light!.intensity = i; n.light!.color = c
    n.eulerAngles = e; scene.rootNode.addChildNode(n)
}
light(.directional, 1000, color(0xFFF1DC), SCNVector3(-0.6, -0.4, 0))
light(.directional, 700, color(0xFFD8E4), SCNVector3(-0.4, .pi * 0.85, 0))
light(.ambient, 560, color(0xEEF0FF), SCNVector3Zero)
let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = cam
let cat = renderer.snapshot(atTime: 0, with: CGSize(width: N, height: N), antialiasingMode: .multisampling4X)

// 2. Compose the tile.
let ctx = CGContext(data: nil, width: Int(N), height: Int(N), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let rect = CGRect(x: 0, y: 0, width: N, height: N)
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(0xF0524A).cgColor, color(0xB8141F).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(bg, startCenter: CGPoint(x: N * 0.5, y: N * 0.62), startRadius: 0,
                       endCenter: CGPoint(x: N * 0.5, y: N * 0.5), endRadius: N * 0.75, options: [.drawsAfterEndLocation])
// Soft golden halo behind her head.
let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(0xFFE7A0, 0.85).cgColor, color(0xFFC94A, 0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(halo, startCenter: CGPoint(x: N * 0.5, y: N * 0.5), startRadius: N * 0.1,
                       endCenter: CGPoint(x: N * 0.5, y: N * 0.5), endRadius: N * 0.48, options: [])
// Gold ring.
ctx.setStrokeColor(color(0xF2C14E).cgColor)
ctx.setLineWidth(N * 0.028)
ctx.strokeEllipse(in: rect.insetBy(dx: N * 0.07, dy: N * 0.07))
// Blossoms in two corners.
func flower(_ c: CGPoint, _ r: CGFloat) {
    ctx.setFillColor(color(0xFFC2D4).cgColor)
    for i in 0..<5 {
        let a = CGFloat(i) / 5 * .pi * 2 + 0.3
        let p = CGPoint(x: c.x + cos(a) * r * 0.9, y: c.y + sin(a) * r * 0.9)
        ctx.fillEllipse(in: CGRect(x: p.x - r * 0.62, y: p.y - r * 0.62, width: r * 1.24, height: r * 1.24))
    }
    ctx.setFillColor(color(0xE8507A).cgColor)
    ctx.fillEllipse(in: CGRect(x: c.x - r * 0.32, y: c.y - r * 0.32, width: r * 0.64, height: r * 0.64))
}
flower(CGPoint(x: N * 0.13, y: N * 0.86), N * 0.06)
flower(CGPoint(x: N * 0.25, y: N * 0.93), N * 0.04)
flower(CGPoint(x: N * 0.88, y: N * 0.14), N * 0.055)
// The kitten, a little up so her face is the center.
var proposed = CGRect(x: 0, y: 0, width: N, height: N)
let catImage = cat.cgImage(forProposedRect: &proposed, context: nil, hints: nil)!
ctx.draw(catImage, in: CGRect(x: -N * 0.08, y: -N * 0.16, width: N * 1.16, height: N * 1.16))

let out = root.appendingPathComponent("CatCart/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: out)
print("wrote \(out.path)")

// Draws the WinterApp icon (a snowflake in a winter-night sky) into assets/icon.png.
// Only needed if you want to change the icon:   swift tools/make_icon.swift

import Cocoa

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/icon.png"
let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("could not create a drawing context")
}

// The standard Mac icon shape: a rounded tile with some empty margin around it
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil))
ctx.clip()

// Sky: deep blue at the top, lighter towards the bottom
let sky = CGGradient(colorsSpace: space, colors: [
    CGColor(red: 0.07, green: 0.15, blue: 0.38, alpha: 1),
    CGColor(red: 0.16, green: 0.36, blue: 0.70, alpha: 1),
    CGColor(red: 0.45, green: 0.68, blue: 0.93, alpha: 1),
] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

// Soft falling flakes in the background (a fixed sequence, so the icon comes out the same every time)
var seed: UInt64 = 20261203
func next() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat((seed >> 33) % 10_000) / 10_000
}
let dot = CGGradient(colorsSpace: space, colors: [
    CGColor(red: 1, green: 1, blue: 1, alpha: 1),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.6),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0),
] as CFArray, locations: [0, 0.45, 1])!
let center = CGPoint(x: S / 2, y: S / 2)
var placed = 0
while placed < 46 {
    let p = CGPoint(x: tile.minX + next() * tile.width, y: tile.minY + next() * tile.height)
    let r = 7 + next() * next() * 30
    let a = 0.35 + next() * 0.6
    if hypot(p.x - center.x, p.y - center.y) < 300 { continue }   // keep the middle clear for the big flake
    ctx.saveGState()
    ctx.setAlpha(a)
    ctx.drawRadialGradient(dot, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    ctx.restoreGState()
    placed += 1
}

// The snowflake: six arms, each with two pairs of side branches
let flake = CGMutablePath()
let arm: CGFloat = 262
for k in 0..<6 {
    let a = CGFloat(k) * .pi / 3 + .pi / 2
    let dir = CGPoint(x: cos(a), y: sin(a))
    flake.move(to: center)
    flake.addLine(to: CGPoint(x: center.x + dir.x * arm, y: center.y + dir.y * arm))
    for (along, len) in [(0.46, 92.0), (0.74, 62.0)] as [(CGFloat, CGFloat)] {
        let base = CGPoint(x: center.x + dir.x * arm * along, y: center.y + dir.y * arm * along)
        for side in [-1.0, 1.0] as [CGFloat] {
            let b = a + side * .pi / 3
            flake.move(to: base)
            flake.addLine(to: CGPoint(x: base.x + cos(b) * len, y: base.y + sin(b) * len))
        }
    }
}
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: CGColor(red: 0.02, green: 0.08, blue: 0.28, alpha: 0.55))
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
ctx.setLineWidth(38)
ctx.addPath(flake)
ctx.strokePath()

guard let image = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
    fatalError("could not make the PNG")
}
let url = URL(fileURLWithPath: out)
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try png.write(to: url)
print("Wrote \(out)")

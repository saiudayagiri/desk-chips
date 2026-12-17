// Draws DeskChips' app icon (the two-chip mark on a Mac-style tile) and writes Resources/AppIcon.icns.
//
//     swift tools/make_icon.swift
//
// Also writes docs/icon.png for the website and README.
import AppKit

let blue = CGColor(srgbRed: 0x06 / 255, green: 0x73 / 255, blue: 0xf9 / 255, alpha: 1)
let soft = CGColor(srgbRed: 0xe6 / 255, green: 0xf0 / 255, blue: 0xff / 255, alpha: 1)

func icon(_ size: Int) -> Data {
    let s = CGFloat(size), k = s / 1024
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: k, y: -k)          // draw in a 1024 grid, top-left origin
    func round(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    // Tile on Apple's icon grid (824 pt inside 1024), with a soft drop shadow.
    let tile = round(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: CGColor(gray: 0, alpha: 0.22))
    ctx.addPath(tile); ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [CGColor(gray: 1, alpha: 1),
                                   CGColor(srgbRed: 0.91, green: 0.94, blue: 0.98, alpha: 1)] as CFArray,
                          locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    ctx.restoreGState()

    // The mark: a solid date chip over a dashed meeting chip.
    ctx.addPath(round(CGRect(x: 232, y: 250, width: 560, height: 220), 64))
    ctx.setFillColor(blue); ctx.fillPath()
    let lower = round(CGRect(x: 244, y: 566, width: 536, height: 208), 58)
    ctx.addPath(lower); ctx.setFillColor(soft); ctx.fillPath()
    ctx.addPath(lower)
    ctx.setStrokeColor(blue)
    ctx.setLineWidth(size <= 32 ? 40 : 26)            // thicker so it survives at tab size
    ctx.setLineDash(phase: 0, lengths: size <= 32 ? [] : [58, 36])
    ctx.strokePath()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! icon(base).write(to: set.appendingPathComponent("icon_\(base)x\(base).png"))
    try! icon(base * 2).write(to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let out = root.appendingPathComponent("Resources/AppIcon.icns").path
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", out]
try! p.run(); p.waitUntilExit()
try! icon(512).write(to: root.appendingPathComponent("docs/icon.png"))
print("wrote \(out) and docs/icon.png")

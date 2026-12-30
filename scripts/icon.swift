// Додає іконку та колір запуску в каталог ресурсів: swift scripts/icon.swift Assets/Assets.xcassets
import CoreGraphics
import Foundation
import ImageIO

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let iconDir = root.appendingPathComponent("AppIcon.appiconset")
let colorDir = root.appendingPathComponent("Launch.colorset")
for d in [iconDir, colorDir] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, a])!
}
func gradient(_ a: Int, _ b: Int, _ from: CGFloat, _ to: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: [color(a), color(b)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: from), end: CGPoint(x: 512, y: to), options: [])
}

gradient(0x160A30, 0x6A1FB8, 1024, 0)
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: 132, y: 132, width: 760, height: 760))
ctx.clip()
gradient(0xFFD23C, 0xFF2FA0, 892, 132)
ctx.restoreGState()
ctx.setFillColor(color(0x4A1788))
for i in 0..<5 { ctx.fill(CGRect(x: 100, y: 160 + CGFloat(i) * 66, width: 824, height: 30 - CGFloat(i) * 5)) }

// Траєкторія рикошету
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setShadow(offset: .zero, blur: 50, color: color(0x28E6FF))
ctx.setStrokeColor(color(0x28E6FF))
ctx.setLineWidth(34)
ctx.addLines(between: [CGPoint(x: 90, y: 330), CGPoint(x: 330, y: 80), CGPoint(x: 512, y: 512)])
ctx.strokePath()

let heroURL = root.appendingPathComponent("Sprites.spriteatlas/hero.imageset/hero.png")
let hero = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(heroURL as CFURL, nil)!, 0, nil)!
ctx.setShadow(offset: CGSize(width: 24, height: -30), blur: 40, color: color(0x000000, 0.6))
ctx.interpolationQuality = .high
ctx.translateBy(x: 512, y: 540)
ctx.rotate(by: 1.18)
let k: CGFloat = 4.6
let w = CGFloat(hero.width) * k, h = CGFloat(hero.height) * k
ctx.draw(hero, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))

let out = CGImageDestinationCreateWithURL(iconDir.appendingPathComponent("icon.png") as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(out) else { fatalError("icon write failed") }

let info = #""info":{"author":"xcode","version":1}"#
try #"{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],\#(info)}"#
    .write(to: iconDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try #"{"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"0x16","green":"0x0A","blue":"0x30","alpha":"1.000"}}}],\#(info)}"#
    .write(to: colorDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

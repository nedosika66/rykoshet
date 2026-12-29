// Генерує Assets.xcassets з іконкою та кольором запуску: swift scripts/icon.swift <тека>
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
func shape(_ c: CGColor, _ pts: [(CGFloat, CGFloat)], dx: CGFloat = 0, dy: CGFloat = 0) {
    ctx.setFillColor(c)
    ctx.addLines(between: pts.map { CGPoint(x: $0.0 + dx, y: $0.1 + dy) })
    ctx.closePath()
    ctx.fillPath()
}
func disc(_ c: CGColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
let back = color(0x14213D), cream = color(0xFFF1D0), red = color(0xFF5A5F), gold = color(0xFFC93C)
let shade = color(0x000000, 0.38)

ctx.setFillColor(back)
ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
disc(shade, 540, 470, 400)
disc(gold, 512, 502, 400)
let scarf: [(CGFloat, CGFloat)] = [(330, 330), (512, 250), (694, 330), (720, 230), (600, 170), (640, 40), (540, 70), (490, 165), (310, 235)]
let head: [(CGFloat, CGFloat)] = [(236, 850), (410, 706), (614, 706), (788, 850), (806, 530), (512, 220), (218, 530)]
shape(shade, scarf, dx: 28, dy: -32)
shape(red, scarf)
shape(shade, head, dx: 28, dy: -32)
shape(cream, head)
shape(red, [(278, 770), (372, 690), (284, 610)])
shape(red, [(746, 770), (652, 690), (740, 610)])
disc(back, 400, 520, 38)
disc(back, 624, 520, 38)
disc(back, 512, 262, 46)

let out = CGImageDestinationCreateWithURL(iconDir.appendingPathComponent("icon.png") as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(out) else { fatalError("icon write failed") }

let info = #""info":{"author":"xcode","version":1}"#
try "{\(info)}".write(to: root.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try #"{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],\#(info)}"#
    .write(to: iconDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try #"{"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"0x14","green":"0x21","blue":"0x3D","alpha":"1.000"}}}],\#(info)}"#
    .write(to: colorDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

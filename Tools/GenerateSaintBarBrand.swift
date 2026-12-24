// SPDX-License-Identifier: GPL-3.0-or-later
// SaintBar for Intel Mac (unofficial fork) brand assets, drawn from code so
// the fork does not need to ship binary icon files: the upstream Vorssaint
// name/logo/icon are trademarks and must not be used by unofficial builds
// (see TRADEMARKS.md). Generates, into the directory given as argv[1]:
//   AppIcon-Default.png  1024x1024 app icon master
//   logo.png             1024x1024 transparent mark (menu bar / BrandMark)
// Usage: swift Tools/GenerateSaintBarBrand.swift <output-dir>
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/brand-src"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let navy = NSColor(calibratedRed: 0.043, green: 0.165, blue: 0.290, alpha: 1)   // #0B2A4A
let steel = NSColor(calibratedRed: 0.090, green: 0.333, blue: 0.498, alpha: 1)  // #17557F
let amber = NSColor(calibratedRed: 0.949, green: 0.663, blue: 0.106, alpha: 1)  // #F2A91B
let teal = NSColor(calibratedRed: 0.110, green: 0.839, blue: 0.761, alpha: 1)   // #1CD6C2

func canvas(_ px: Int) -> (NSBitmapImageRep, NSGraphicsContext)? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0),
          let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    rep.size = NSSize(width: px, height: px)
    return (rep, ctx)
}

func drawS(centerX: CGFloat, baselineY: CGFloat, fontSize: CGFloat, color: NSColor) {
    let font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let text = "S" as NSString
    let size = text.size(withAttributes: attrs)
    text.draw(at: NSPoint(x: centerX - size.width / 2, y: baselineY), withAttributes: attrs)
}

func write(_ rep: NSBitmapImageRep, _ name: String) {
    guard let data = rep.representation(using: .png, properties: [:]) else {
        print("failed to encode \(name)"); exit(1)
    }
    do { try data.write(to: URL(fileURLWithPath: "\(outDir)/\(name)")) }
    catch { print("failed to write \(name): \(error)"); exit(1) }
}

// MARK: - logo.png (transparent mark: amber menu bar over a navy S)
if let (rep, ctx) = canvas(1024) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    amber.setFill()
    NSBezierPath(roundedRect: NSRect(x: 90, y: 634, width: 844, height: 140),
                 xRadius: 70, yRadius: 70).fill()
    drawS(centerX: 512, baselineY: 150, fontSize: 470, color: navy)
    NSGraphicsContext.restoreGraphicsState()
    write(rep, "logo.png")
} else { print("canvas failed"); exit(1) }

// MARK: - AppIcon-Default.png (squircle, menu bar with dots, white S, ticks)
if let (rep, ctx) = canvas(1024) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let squircle = NSBezierPath(roundedRect: NSRect(x: 40, y: 40, width: 944, height: 944),
                                xRadius: 220, yRadius: 220)
    NSGradient(colors: [steel, navy])?.draw(in: squircle, angle: -90)
    // Amber menu bar near the top (bottom-up coordinates).
    amber.setFill()
    NSBezierPath(roundedRect: NSRect(x: 150, y: 704, width: 724, height: 104),
                 xRadius: 52, yRadius: 52).fill()
    navy.setFill()
    for cx in [242.0, 352.0, 462.0] {
        NSBezierPath(ovalIn: NSRect(x: cx - 28, y: 756 - 28, width: 56, height: 56)).fill()
    }
    NSBezierPath(roundedRect: NSRect(x: 638, y: 756 - 20, width: 150, height: 40),
                 xRadius: 20, yRadius: 20).fill()
    drawS(centerX: 512, baselineY: 218, fontSize: 420, color: .white)
    // Teal ticks along the bottom, like menu bar readouts.
    teal.setFill()
    for i in 0..<5 {
        let x = 300.0 + Double(i) * 96.0
        NSBezierPath(roundedRect: NSRect(x: x, y: 118, width: 44, height: 62),
                     xRadius: 12, yRadius: 12).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    write(rep, "AppIcon-Default.png")
} else { print("canvas failed"); exit(1) }

print("SaintBar brand assets written to \(outDir)")

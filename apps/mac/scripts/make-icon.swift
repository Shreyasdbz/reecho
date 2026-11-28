#!/usr/bin/env swift  // make-icon.swift  // Draws Reecho's app icon and menu bar glyphs from code, so the artwork is
// original, reviewable and reproducible. Run from apps/mac:
//
//     swift scripts/make-icon.swift
//
// It rewrites Reecho/Assets.xcassets: AppIcon.appiconset (every macOS size)
// and one template PDF per menu bar glyph. The drawing is described in
// docs/design/design-system.md; change both together.

import AppKit
import CoreGraphics
import Foundation

let assets = URL(fileURLWithPath: "Reecho/Assets.xcassets", isDirectory: true)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: colorSpace,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
        ]) ?? CGColor(gray: 0, alpha: alpha)
}

func write(_ data: Data, to url: URL) {
    do {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    } catch {
        FileHandle.standardError.write(Data("Could not write \(url.path): \(error)\n".utf8))
        exit(1)
    }
}

// The mark: a voice and its echo. Seven upright rounded bars, tallest in the middle, each pair
// further out shorter and fainter. `heights` are fractions of the tallest bar.
let barHeights: [CGFloat] = [0.20, 0.38, 0.64, 1.0, 0.64, 0.38, 0.20]
let barOpacities: [CGFloat] = [0.38, 0.62, 0.86, 1.0, 0.86, 0.62, 0.38]

/// Rounded bars centred in `rect`. `gap` is the space between bars as a fraction of a bar's width.
func bars(heights: [CGFloat], in rect: CGRect, gap: CGFloat) -> [CGRect] {
    let count = CGFloat(heights.count)
    let width = rect.width / (count + (count - 1) * gap)
    return heights.enumerated().map { index, height in
        let barHeight = max(width, rect.height * height)
        return CGRect(
            x: rect.minX + CGFloat(index) * width * (1 + gap), y: rect.midY - barHeight / 2, width: width,
            height: barHeight)
    }
}

func capsule(_ rect: CGRect) -> CGPath {
    let radius = min(rect.width, rect.height) / 2
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// A superellipse, the continuous-corner shape of macOS icons.
func squircle(_ rect: CGRect, exponent: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let steps = 720
    for step in 0...steps {
        let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
        let (cosine, sine) = (cos(angle), sin(angle))
        let x = pow(abs(cosine), 2 / exponent) * (cosine < 0 ? -1 : 1)
        let y = pow(abs(sine), 2 / exponent) * (sine < 0 ? -1 : 1)
        let point = CGPoint(x: rect.midX + x * rect.width / 2, y: rect.midY + y * rect.height / 2)
        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

/// The app icon at `pixels` square.
func appIcon(pixels: Int) -> Data {
    guard
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { exit(1) }
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    // Apple's macOS icon grid: an 824 pt tile centred on a 1024 pt canvas, with room for its shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(tile)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.30))
    context.addPath(shape)
    context.setFillColor(color(0x3A0F2D))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    // Deep violet-maroon, lighter toward the top left.
    let gradient = CGGradient(
        colorsSpace: colorSpace, colors: [color(0x8A2C67), color(0x5A1845), color(0x2C0B23)] as CFArray,
        locations: [0, 0.5, 1])
    if let gradient {
        context.drawLinearGradient(
            gradient, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY),
            options: [])
    }
    // A soft glow behind the mark, so the centre bar reads as the source.
    let glow = CGGradient(
        colorsSpace: colorSpace, colors: [color(0xE7A3CB, 0.30), color(0xE7A3CB, 0)] as CFArray, locations: [0, 1])
    if let glow {
        context.drawRadialGradient(
            glow, startCenter: CGPoint(x: tile.midX, y: tile.midY), startRadius: 0,
            endCenter: CGPoint(x: tile.midX, y: tile.midY), endRadius: 400, options: [])
    }
    // A hairline highlight along the top edge.
    context.addPath(shape)
    context.setStrokeColor(color(0xFFFFFF, 0.14))
    context.setLineWidth(6)
    context.strokePath()
    context.restoreGState()

    // Small sizes drop the faintest pair of bars so the rest stay crisp.
    let small = pixels <= 32
    let heights = small ? Array(barHeights[1...5]) : barHeights
    let opacities = small ? Array(barOpacities[1...5]) : barOpacities
    let area = tile.insetBy(dx: small ? 180 : 168, dy: 214)
    for (rect, opacity) in zip(bars(heights: heights, in: area, gap: small ? 0.6 : 0.66), opacities) {
        context.addPath(capsule(rect))
        context.setFillColor(color(0xFFFFFF, small ? max(opacity, 0.7) : opacity))
        context.fillPath()
    }

    guard let image = context.makeImage(),
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { exit(1) }
    return data
}

/// A menu bar glyph as a one-page vector PDF, 18 pt square, black on clear (a template image).
func glyph(_ draw: (CGContext, CGRect) -> Void) -> Data {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 18, height: 18)
    guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, nil)
    else { exit(1) }
    context.beginPDFPage(nil)
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    draw(context, box)
    context.endPDFPage()
    context.closePDF()
    return data as Data
}

let glyphHeights: [CGFloat] = [0.30, 0.62, 1.0, 0.62, 0.30]
let glyphArea = CGRect(x: 2.5, y: 3, width: 13, height: 12)

let glyphs: [(name: String, draw: (CGContext, CGRect) -> Void)] = [
    // Idle: the mark, five bars.
    (
        "MenuIdle",
        { context, _ in
            for rect in bars(heights: glyphHeights, in: glyphArea, gap: 0.75) { context.addPath(capsule(rect)) }
            context.fillPath()
        }
    ),
    // Recording: the mark cut out of a filled lozenge, so the item visibly "lights up".
    (
        "MenuRecording",
        { context, box in
            context.addPath(
                CGPath(roundedRect: box.insetBy(dx: 0.5, dy: 1.5), cornerWidth: 5, cornerHeight: 5, transform: nil))
            for rect in bars(heights: glyphHeights, in: glyphArea.insetBy(dx: 1.5, dy: 1.75), gap: 0.75) {
                context.addPath(capsule(rect))
            }
            context.fillPath(using: .evenOdd)
        }
    ),
    // Locked: the recording lozenge with a padlock where the centre bar was; the recording carries on
    // with no key held.
    (
        "MenuLocked",
        { context, box in
            context.addPath(
                CGPath(roundedRect: box.insetBy(dx: 0.5, dy: 1.5), cornerWidth: 5, cornerHeight: 5, transform: nil))
            let all = bars(heights: glyphHeights, in: glyphArea.insetBy(dx: 1.5, dy: 1.75), gap: 0.75)
            for (index, rect) in all.enumerated() where index == 0 || index == 4 { context.addPath(capsule(rect)) }
            let body = CGRect(x: box.midX - 2.9, y: box.midY - 3.4, width: 5.8, height: 4.4)
            context.addPath(CGPath(roundedRect: body, cornerWidth: 1.1, cornerHeight: 1.1, transform: nil))
            context.fillPath(using: .evenOdd)
            // The shackle is cut out as a stroke, apart from the body so the two do not cancel.
            let shackle = CGMutablePath()
            shackle.move(to: CGPoint(x: box.midX - 1.6, y: body.maxY + 0.45))
            shackle.addLine(to: CGPoint(x: box.midX - 1.6, y: body.maxY + 1.5))
            shackle.addArc(
                center: CGPoint(x: box.midX, y: body.maxY + 1.5), radius: 1.6, startAngle: .pi, endAngle: 0,
                clockwise: true)
            shackle.addLine(to: CGPoint(x: box.midX + 1.6, y: body.maxY + 0.45))
            context.setBlendMode(.clear)
            context.addPath(shackle.copy(strokingWithWidth: 1.1, lineCap: .butt, lineJoin: .round, miterLimit: 1))
            context.fillPath()
            context.setBlendMode(.normal)
        }
    ),
    // Processing: the bars at rest, as dots: the sound is in, the text is not out yet.
    (
        "MenuProcessing",
        { context, _ in
            for (rect, opacity) in zip(
                bars(heights: [0, 0, 0, 0, 0], in: glyphArea, gap: 0.75), [0.45, 0.7, 1, 0.7, 0.45])
            {
                context.setFillColor(CGColor(gray: 0, alpha: opacity))
                context.addPath(capsule(rect))
                context.fillPath()
            }
        }
    ),
    // Attention: the centre bar becomes an exclamation mark.
    (
        "MenuAttention",
        { context, _ in
            let all = bars(heights: glyphHeights, in: glyphArea, gap: 0.75)
            for (index, rect) in all.enumerated() where index != 2 {
                context.setFillColor(CGColor(gray: 0, alpha: 0.5))
                context.addPath(capsule(rect))
                context.fillPath()
            }
            let centre = all[2]
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            let stem = CGRect(x: centre.midX - 1.1, y: centre.minY + 4, width: 2.2, height: centre.height - 4)
            context.addPath(capsule(stem))
            context.addEllipse(in: CGRect(x: centre.midX - 1.25, y: centre.minY, width: 2.5, height: 2.5))
            context.fillPath()
        }
    ),
]

// App icon set.
let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        write(appIcon(pixels: points * scale), to: iconSet.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}

func json(_ object: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])) ?? Data()
}

let info = ["author": "xcode", "version": 1] as [String: Any]
write(json(["images": images, "info": info]), to: iconSet.appendingPathComponent("Contents.json"))
write(json(["info": info]), to: assets.appendingPathComponent("Contents.json"))

for (name, draw) in glyphs {
    let folder = assets.appendingPathComponent("\(name).imageset")
    write(glyph(draw), to: folder.appendingPathComponent("\(name).pdf"))
    write(
        json([
            "images": [["idiom": "universal", "filename": "\(name).pdf"]], "info": info,
            "properties": ["template-rendering-intent": "template", "preserves-vector-representation": true],
        ]), to: folder.appendingPathComponent("Contents.json"))
}
// The accent colour: the values of `Palette.accent` in ReechoCore, which a test compares with this file.
func accent(_ hex: Int, _ appearances: [[String: String]]) -> [String: Any] {
    let part = { (shift: Int) in String(format: "0x%02X", (hex >> shift) & 0xFF) }
    var entry: [String: Any] = [
        "idiom": "universal",
        "color": [
            "color-space": "srgb",
            "components": ["red": part(16), "green": part(8), "blue": part(0), "alpha": "1.000"],
        ],
    ]
    if !appearances.isEmpty { entry["appearances"] = appearances }
    return entry
}
let dark = ["appearance": "luminosity", "value": "dark"]
let high = ["appearance": "contrast", "value": "high"]
write(
    json([
        "colors": [
            accent(0x8A2C67, []), accent(0xC76AA6, [dark]), accent(0x6B1D4F, [high]),
            accent(0xE3A3CB, [dark, high]),
        ], "info": info,
    ]), to: assets.appendingPathComponent("AccentColor.colorset/Contents.json"))

print("Wrote \(images.count) icon sizes and \(glyphs.count) menu bar glyphs to \(assets.path)")

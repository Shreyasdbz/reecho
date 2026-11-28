#!/usr/bin/env swift  // Draws the menu bar glyphs and accent catalog. The app icon lives in
// Reecho/AppIcon.icon and is edited in Icon Composer. Run from apps/mac.

import AppKit
import CoreGraphics
import Foundation

let assets = URL(fileURLWithPath: "Reecho/Assets.xcassets", isDirectory: true)
func write(_ data: Data, to url: URL) {
    do {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    } catch {
        FileHandle.standardError.write(Data("Could not write \(url.path): \(error)\n".utf8))
        exit(1)
    }
}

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
            // The shackle is a stroke turned into an outline, so it is cut out with the body.
            let shackle = CGMutablePath()
            shackle.move(to: CGPoint(x: box.midX - 1.6, y: body.maxY))
            shackle.addLine(to: CGPoint(x: box.midX - 1.6, y: body.maxY + 1.3))
            shackle.addArc(
                center: CGPoint(x: box.midX, y: body.maxY + 1.3), radius: 1.6, startAngle: .pi, endAngle: 0,
                clockwise: true)
            shackle.addLine(to: CGPoint(x: box.midX + 1.6, y: body.maxY))
            context.addPath(shackle.copy(strokingWithWidth: 1.1, lineCap: .butt, lineJoin: .round, miterLimit: 1))
            context.fillPath(using: .evenOdd)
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

func json(_ object: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])) ?? Data()
}

let info = ["author": "xcode", "version": 1] as [String: Any]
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

print("Wrote \(glyphs.count) menu bar glyphs and the accent color to \(assets.path)")

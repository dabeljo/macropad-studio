#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws the app icon: the pad as a product shot — a glass plate holding a graphite deck,
/// six light keycaps with one backlit in neon blue, and a brushed-steel knob. Vector-drawn
/// so it is reproducible from source and still reads in a 16 pt privacy-pane row.

let canvas: CGFloat = 1024
let space = CGColorSpaceCreateDeviceRGB()

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func white(_ v: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: v, green: v, blue: v, alpha: a)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func circlePath(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                             width: radius * 2, height: radius * 2), transform: nil)
}

func fill(_ ctx: CGContext, _ path: CGPath, _ c: CGColor) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setFillColor(c)
    ctx.fillPath()
    ctx.restoreGState()
}

func fillGradient(_ ctx: CGContext, _ path: CGPath, _ colors: [CGColor],
                  start: CGPoint, end: CGPoint) {
    guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray,
                                    locations: colors.count == 2 ? [0, 1] : nil) else { return }
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(gradient, start: start, end: end, options: [])
    ctx.restoreGState()
}

func fillRadial(_ ctx: CGContext, _ path: CGPath, _ colors: [CGColor],
                center: CGPoint, radius: CGFloat, start: CGFloat = 0) {
    guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray,
                                    locations: colors.count == 2 ? [0, 1] : nil) else { return }
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: start,
                           endCenter: center, endRadius: radius, options: [])
    ctx.restoreGState()
}

func stroke(_ ctx: CGContext, _ path: CGPath, _ c: CGColor, width: CGFloat) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setStrokeColor(c)
    ctx.setLineWidth(width)
    ctx.strokePath()
    ctx.restoreGState()
}

/// The glass plate the whole thing sits on.
func drawGlass(_ ctx: CGContext, body: CGRect) {
    let bodyPath = roundedPath(body, 196)
    fillGradient(ctx, bodyPath, [rgb(226, 238, 253), rgb(170, 200, 240)],
                 start: CGPoint(x: body.midX, y: body.maxY),
                 end: CGPoint(x: body.midX, y: body.minY))

    // A single diagonal specular sweep across the top, as on the reference.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.translateBy(x: body.midX, y: body.midY)
    ctx.rotate(by: .pi * 0.13)
    let band = CGRect(x: -body.width, y: 40, width: body.width * 2, height: 300)
    fillGradient(ctx, CGPath(rect: band, transform: nil),
                 [white(1, 0), white(1, 0.65), white(1, 0)],
                 start: CGPoint(x: 0, y: band.minY), end: CGPoint(x: 0, y: band.maxY))
    ctx.restoreGState()

    // Cool shadow along the inside of the bottom edge, then a bright rim all round.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    fillGradient(ctx, bodyPath, [rgb(90, 125, 180, 0), rgb(90, 125, 180, 0.35)],
                 start: CGPoint(x: body.midX, y: body.midY), end: CGPoint(x: body.midX, y: body.minY))
    ctx.restoreGState()
    fillRadial(ctx, bodyPath, [rgb(120, 160, 220, 0), rgb(120, 160, 220, 0.12)],
               center: CGPoint(x: body.midX, y: body.midY), radius: body.width * 0.62)
    stroke(ctx, bodyPath, white(1, 0.85), width: 5)
}

/// The graphite deck, its silver rim and its shadow.
func drawDeck(_ ctx: CGContext, rect: CGRect, radius: CGFloat) {
    let deck = roundedPath(rect, radius)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 34,
                  color: CGColor(gray: 0, alpha: 0.45))
    fillGradient(ctx, deck, [rgb(78, 82, 88), rgb(40, 43, 47)],
                 start: CGPoint(x: rect.midX, y: rect.maxY),
                 end: CGPoint(x: rect.midX, y: rect.minY))
    ctx.restoreGState()

    // Rim: dark on top, bright along the bottom, which is what makes it a solid block.
    stroke(ctx, deck, rgb(150, 156, 164, 0.9), width: 6)
    ctx.saveGState()
    ctx.addPath(deck)
    ctx.clip()
    fillGradient(ctx, deck, [rgb(255, 255, 255, 0.35), rgb(255, 255, 255, 0)],
                 start: CGPoint(x: rect.midX, y: rect.minY + 26),
                 end: CGPoint(x: rect.midX, y: rect.minY + 90))
    fillGradient(ctx, deck, [CGColor(gray: 0, alpha: 0.35), CGColor(gray: 0, alpha: 0)],
                 start: CGPoint(x: rect.midX, y: rect.maxY),
                 end: CGPoint(x: rect.midX, y: rect.maxY - 70))
    ctx.restoreGState()
}

/// A light keycap sitting in a dark well.
func drawKey(_ ctx: CGContext, rect: CGRect, radius: CGFloat, backlit: Bool) {
    // Well: a dark surround so the cap looks inset in the deck.
    fill(ctx, roundedPath(rect.insetBy(dx: -9, dy: -9), radius + 9), CGColor(gray: 0, alpha: 0.55))

    let cap = roundedPath(rect, radius)
    if backlit {
        fillGradient(ctx, cap, [rgb(58, 92, 128), rgb(28, 46, 66)],
                     start: CGPoint(x: rect.midX, y: rect.maxY),
                     end: CGPoint(x: rect.midX, y: rect.minY))
        // Neon rim: two passes so the line has a halo.
        ctx.saveGState()
        ctx.addPath(roundedPath(rect.insetBy(dx: 4, dy: 4), radius - 4))
        ctx.setStrokeColor(rgb(70, 186, 255, 0.95))
        ctx.setLineWidth(8)
        ctx.setShadow(offset: .zero, blur: 26, color: rgb(60, 170, 255, 0.95))
        ctx.strokePath()
        ctx.restoreGState()
        stroke(ctx, roundedPath(rect.insetBy(dx: 4, dy: 4), radius - 4), white(1, 0.75), width: 2)
    } else {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 14,
                      color: CGColor(gray: 0, alpha: 0.5))
        fillGradient(ctx, cap, [rgb(214, 217, 220), rgb(166, 170, 175)],
                     start: CGPoint(x: rect.midX, y: rect.maxY),
                     end: CGPoint(x: rect.midX, y: rect.minY))
        ctx.restoreGState()

        fillGradient(ctx, cap, [white(1, 0.45), white(1, 0)],
                     start: CGPoint(x: rect.midX, y: rect.maxY),
                     end: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.35))
        stroke(ctx, cap, white(1, 0.9), width: 3)
        stroke(ctx, roundedPath(rect.insetBy(dx: 2, dy: 2), radius - 2),
               CGColor(gray: 0, alpha: 0.22), width: 2)
    }
}

/// Brushed-steel knob with a knurled edge and a white indicator.
func drawKnob(_ ctx: CGContext, center: CGPoint, radius: CGFloat) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26,
                  color: CGColor(gray: 0, alpha: 0.55))

    // Body.
    fillGradient(ctx, circlePath(center, radius),
                 [rgb(200, 206, 214), rgb(96, 103, 112)],
                 start: CGPoint(x: center.x, y: center.y + radius),
                 end: CGPoint(x: center.x, y: center.y - radius))
    ctx.restoreGState()

    // Knurling: fine radial ticks around the rim.
    ctx.saveGState()
    ctx.addPath(circlePath(center, radius))
    ctx.clip()
    let ticks = 132
    for index in 0..<ticks {
        let angle = Double(index) / Double(ticks) * 2 * .pi
        let inner = radius * 0.80
        ctx.move(to: CGPoint(x: center.x + cos(angle) * inner,
                             y: center.y + sin(angle) * inner))
        ctx.addLine(to: CGPoint(x: center.x + cos(angle) * radius,
                                y: center.y + sin(angle) * radius))
    }
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.42))
    ctx.setLineWidth(radius * 0.05)
    ctx.strokePath()
    ctx.restoreGState()

    // Top face: brighter, with the brushed sheen leaning to the upper left.
    let capRadius = radius * 0.80
    fillRadial(ctx, circlePath(center, capRadius),
               [rgb(245, 248, 251), rgb(140, 147, 156)],
               center: CGPoint(x: center.x - capRadius * 0.30,
                               y: center.y + capRadius * 0.34),
               radius: capRadius * 1.7)
    stroke(ctx, circlePath(center, capRadius), CGColor(gray: 0, alpha: 0.30), width: 5)
    stroke(ctx, circlePath(center, capRadius), white(1, 0.85), width: 3)
    stroke(ctx, circlePath(center, radius), white(1, 0.6), width: 3)

    // Indicator, with a shadow so it sits on the metal.
    let indicator = CGRect(x: center.x - 6, y: center.y + 8,
                           width: 12, height: radius * 0.58)
    fill(ctx, roundedPath(indicator.offsetBy(dx: 2, dy: -3), 6), CGColor(gray: 0, alpha: 0.35))
    fill(ctx, roundedPath(indicator, 6), white(0.99))
}

func drawIcon(in ctx: CGContext) {
    // macOS keeps icons inset from the full square.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    drawGlass(ctx, body: body)

    let deck = CGRect(x: 146, y: 236, width: 732, height: 552)
    drawDeck(ctx, rect: deck, radius: 84)

    // Six keys: 3 × 2, big enough that the caps read at 16 pt.
    let keyWidth: CGFloat = 148
    let keyHeight: CGFloat = 180
    let gap: CGFloat = 20
    let firstX = deck.minX + 38
    let topRowTop = deck.maxY - 86

    for row in 0..<2 {
        for column in 0..<3 {
            let x = firstX + CGFloat(column) * (keyWidth + gap)
            let y = topRowTop - CGFloat(row + 1) * keyHeight - CGFloat(row) * gap
            drawKey(ctx, rect: CGRect(x: x, y: y, width: keyWidth, height: keyHeight),
                    radius: 30, backlit: row == 0 && column == 0)
        }
    }

    // The knob stands where the reference puts it: beside both rows, hanging slightly low.
    let knobRadius: CGFloat = 86
    let knobCenter = CGPoint(x: deck.maxX - 26 - knobRadius,
                             y: deck.midY - 6)
    drawKnob(ctx, center: knobCenter, radius: knobRadius)
}

func render(size: Int, to url: URL) {
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("could not create \(size)px context")
    }
    let scale = CGFloat(size) / canvas
    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high
    drawIcon(in: ctx)

    guard let image = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("could not encode \(size)px") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(url.path)") }
}

let args = CommandLine.arguments
let outputDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

// iconutil's required names and sizes.
let variants: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, size) in variants {
    render(size: size, to: outputDir.appendingPathComponent("\(name).png"))
}
render(size: 1024, to: outputDir.appendingPathComponent("icon-preview.png"))
print("wrote \(variants.count + 1) PNGs to \(outputDir.path)")

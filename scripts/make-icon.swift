// Draws the app icon: a jog wheel with a waveform inside it.
// Запуск: swift scripts/make-icon.swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "CDJDeck/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
}

guard let ctx = CGContext(data: nil, width: side, height: side,
                          bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("no context")
}

let full = CGRect(x: 0, y: 0, width: side, height: side)
let centre = CGPoint(x: side / 2, y: side / 2)

// Background.
ctx.setFillColor(color(0x11110F))
ctx.fill(full)

// A soft warm glow behind the platter.
if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                             colors: [color(0x2A1A10), color(0x11110F)] as CFArray,
                             locations: [0, 1]) {
    ctx.drawRadialGradient(gradient, startCenter: centre, startRadius: 0,
                           endCenter: centre, endRadius: CGFloat(side) * 0.6,
                           options: [])
}

// Jog ring.
let ringRadius = CGFloat(side) * 0.355
ctx.setStrokeColor(color(0xFF5A1F))
ctx.setLineWidth(CGFloat(side) * 0.045)
ctx.addArc(center: centre, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Ticks inside the ring, like the dots on a platter edge.
ctx.setFillColor(color(0x2EC4E6))
let ticks = 36
for i in 0..<ticks {
    let angle = Double(i) / Double(ticks) * .pi * 2
    let r = ringRadius - CGFloat(side) * 0.038
    let dot = CGFloat(side) * (i % 9 == 0 ? 0.0095 : 0.0055)
    let x = centre.x + CGFloat(cos(angle)) * r
    let y = centre.y + CGFloat(sin(angle)) * r
    ctx.fillEllipse(in: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2))
}

// Inner platter.
ctx.setFillColor(color(0x1C1C19))
ctx.fillEllipse(in: CGRect(x: centre.x - ringRadius * 0.82, y: centre.y - ringRadius * 0.82,
                           width: ringRadius * 1.64, height: ringRadius * 1.64))

// Waveform inside, symmetric around the middle.
let bars: [CGFloat] = [0.18, 0.34, 0.52, 0.30, 0.68, 0.86, 0.46, 0.96, 0.62, 0.38,
                       0.74, 0.52, 0.28, 0.60, 0.42, 0.22]
let barWidth = CGFloat(side) * 0.021
let gap = CGFloat(side) * 0.0125
let span = CGFloat(bars.count) * (barWidth + gap) - gap
var x = centre.x - span / 2
for (i, value) in bars.enumerated() {
    let maxHeight = CGFloat(side) * 0.175
    let h = maxHeight * value
    ctx.setFillColor(i % 5 == 0 ? color(0xFF5A1F) : color(0xF4F1E8))
    let rect = CGRect(x: x, y: centre.y - h, width: barWidth, height: h * 2)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2,
                       transform: nil))
    ctx.fillPath()
    x += barWidth + gap
}

// Spindle.
ctx.setFillColor(color(0xFF5A1F))
let spindle = CGFloat(side) * 0.022
ctx.fillEllipse(in: CGRect(x: centre.x - spindle, y: centre.y - spindle,
                           width: spindle * 2, height: spindle * 2))

guard let image = ctx.makeImage() else { fatalError("no image") }
let url = URL(fileURLWithPath: output)
guard let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                        UTType.png.identifier as CFString, 1, nil) else {
    fatalError("no destination")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("write failed") }
print("Готово: \(output)")

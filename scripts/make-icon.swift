import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
let red   = CGColor(red: 0xD7 / 255.0, green: 0x19 / 255.0, blue: 0x21 / 255.0, alpha: 1)
let grey  = CGColor(red: 0.42, green: 0.42, blue: 0.42, alpha: 1)

func dot(_ c: CGContext, _ x: Double, _ y: Double, _ r: Double, _ color: CGColor) {
    c.setFillColor(color)
    c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

/// Круг из точек: вертушка. Красная точка — метка, как CUE на волне.
func platter(_ c: CGContext, _ s: Double, needle: Bool, light: Bool) {
    c.setFillColor(light ? white : black)
    c.fill(CGRect(x: 0, y: 0, width: s, height: s))
    let ink = light ? black : white
    let k = s / 1024, mid = s / 2, ring = 330.0 * k
    let count = 24
    if needle {
        c.setStrokeColor(ink)
        c.setLineWidth(26 * k)
        c.move(to: CGPoint(x: mid, y: mid))
        c.addLine(to: CGPoint(x: mid, y: mid + 246 * k))
        c.strokePath()
    }
    for i in 0..<count {
        let a = .pi / 2 - Double(i) / Double(count) * 2 * .pi
        let top = i == 0
        dot(c, mid + cos(a) * ring, mid + sin(a) * ring, (top ? 48 : 40) * k, top ? red : ink)
    }
    dot(c, mid, mid, 54 * k, ink)
}

/// Как ручки в приложении: белое кольцо, стрелка и красная ось.
func knobStyle(_ c: CGContext, _ s: Double) {
    c.setFillColor(black)
    c.fill(CGRect(x: 0, y: 0, width: s, height: s))
    let k = s / 1024, mid = s / 2, ring = 330.0 * k
    for i in 0..<24 {
        let a = .pi / 2 - Double(i) / 24.0 * 2 * .pi
        dot(c, mid + cos(a) * ring, mid + sin(a) * ring, 40 * k, white)
    }
    c.setStrokeColor(white)
    c.setLineWidth(26 * k)
    c.move(to: CGPoint(x: mid, y: mid))
    c.addLine(to: CGPoint(x: mid, y: mid + 246 * k))
    c.strokePath()
    dot(c, mid, mid, 62 * k, red)
}

func variantC(_ c: CGContext, _ s: Double) { platter(c, s, needle: true, light: false) }
func variantD(_ c: CGContext, _ s: Double) { knobStyle(c, s) }
func variantE(_ c: CGContext, _ s: Double) { platter(c, s, needle: true, light: true) }

func render(_ draw: (CGContext, Double) -> Void, _ size: Double) -> CGImage {
    // Без альфы: прозрачность в значке iOS не любит.
    let c = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8,
                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    draw(c, size)
    return c.makeImage()!
}

func write(_ image: CGImage, _ path: String) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                               UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

/// Полный набор размеров для iPad. Одной картинки 1024 мало: iPadOS берёт
/// из каталога 76@2x и 83.5@2x, и без них на экране остаётся старый значок.
func writeAppIconSet(_ draw: (CGContext, Double) -> Void, to dir: String) {
    struct Item { let idiom: String; let size: String; let scale: Int; let px: Double }
    let items: [Item] = [
        Item(idiom: "ipad", size: "20x20", scale: 1, px: 20),
        Item(idiom: "ipad", size: "20x20", scale: 2, px: 40),
        Item(idiom: "ipad", size: "29x29", scale: 1, px: 29),
        Item(idiom: "ipad", size: "29x29", scale: 2, px: 58),
        Item(idiom: "ipad", size: "40x40", scale: 1, px: 40),
        Item(idiom: "ipad", size: "40x40", scale: 2, px: 80),
        Item(idiom: "ipad", size: "76x76", scale: 1, px: 76),
        Item(idiom: "ipad", size: "76x76", scale: 2, px: 152),
        Item(idiom: "ipad", size: "83.5x83.5", scale: 2, px: 167),
    ]
    var lines: [String] = []
    for item in items {
        let name = "icon-\(Int(item.px)).png"
        write(render(draw, item.px), dir + "/" + name)
        lines.append("""
            {
              "filename" : "\(name)",
              "idiom" : "\(item.idiom)",
              "scale" : "\(item.scale)x",
              "size" : "\(item.size)"
            }
        """)
    }
    write(render(draw, 1024), dir + "/icon-1024.png")
    lines.append("""
        {
          "filename" : "icon-1024.png",
          "idiom" : "ios-marketing",
          "scale" : "1x",
          "size" : "1024x1024"
        }
    """)
    let json = """
    {
      "images" : [
    \(lines.joined(separator: ",\n"))
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }
    """
    try? json.write(toFile: dir + "/Contents.json", atomically: true, encoding: .utf8)
    print("набор значков записан:", dir)
}

let out = CommandLine.arguments[1]
if CommandLine.arguments.count > 2 {
    writeAppIconSet(variantD, to: CommandLine.arguments[2])
    exit(0)
}
write(render(variantC, 1024), out + "/icon-C.png")
write(render(variantD, 1024), out + "/icon-D.png")
write(render(variantE, 1024), out + "/icon-E.png")

// лист сравнения: как выглядит в мелких размерах, со скруглением
let sheetW = 620.0, sheetH = 420.0
let sheet = CGContext(data: nil, width: Int(sheetW), height: Int(sheetH), bitsPerComponent: 8,
                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
sheet.setFillColor(CGColor(red: 0.55, green: 0.57, blue: 0.6, alpha: 1))
sheet.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))
let sizes: [Double] = [180, 120, 76, 60]
for (row, draw) in [variantD].enumerated() {
    var x = 40.0
    let y = sheetH - 30 - Double(row) * 190
    for side in sizes {
        let img = render(draw, side * 3)
        sheet.saveGState()
        let rect = CGRect(x: x, y: y - side, width: side, height: side)
        let path = CGPath(roundedRect: rect, cornerWidth: side * 0.225, cornerHeight: side * 0.225, transform: nil)
        sheet.addPath(path); sheet.clip()
        sheet.draw(img, in: rect)
        sheet.restoreGState()
        x += side + 40
    }
}
write(sheet.makeImage()!, out + "/icon-sheet.png")
print("готово")

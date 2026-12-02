// swift scripts/icons.swift      draws the icons of all apps into <folder>/AppIcon.icns and <folder>/docs/icon.png
import AppKit

typealias Draw = (CGContext) -> Void
func rgb(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
let white = rgb(0xF7F6F2)

// Everything is drawn on a 1024 grid with the origin at the bottom left; the plate is the usual 824 square.
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)

func round(_ c: CGContext, _ r: CGRect, _ radius: CGFloat, _ color: CGColor) {
    c.setFillColor(color)
    c.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    c.fillPath()
}

func base(_ c: CGContext, top: Int, bottom: Int) {
    let shape = CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    let k = c.ctm.a    // shadows ignore the scale of the context
    c.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 26 * k, color: rgb(0x000000, 0.32))
    c.addPath(shape); c.setFillColor(rgb(bottom)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape); c.clip()
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(g, start: CGPoint(x: 512, y: plate.maxY), end: CGPoint(x: 512, y: plate.minY), options: [])
    c.restoreGState()
    c.addPath(CGPath(roundedRect: plate.insetBy(dx: 2, dy: 2), cornerWidth: 184, cornerHeight: 184, transform: nil))
    c.setStrokeColor(rgb(0xFFFFFF, 0.10)); c.setLineWidth(4); c.strokePath()
}

let icons: [(String, Draw)] = [
    // the notch, and the music under it
    ("notchplay", { c in
        base(c, top: 0x3A3346, bottom: 0x17141D)
        c.saveGState()
        c.addPath(CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)); c.clip()
        round(c, CGRect(x: 342, y: 808, width: 340, height: 220), 58, rgb(0x050407))
        c.restoreGState()
        let heights: [CGFloat] = [150, 300, 420, 240, 120]
        for (i, h) in heights.enumerated() {
            round(c, CGRect(x: 262 + CGFloat(i) * 111, y: 470 - h / 2, width: 56, height: h), 28, i == 2 ? rgb(0xFF7A59) : white)
        }
    }),
    // a voice that becomes a line of text with its cursor
    ("speaktype", { c in
        base(c, top: 0x1F4A4A, bottom: 0x0B1F22)
        for (i, h) in ([110, 250, 360, 190] as [CGFloat]).enumerated() {
            round(c, CGRect(x: 236 + CGFloat(i) * 92, y: 512 - h / 2, width: 48, height: h), 24, white)
        }
        round(c, CGRect(x: 648, y: 490, width: 44, height: 44), 22, rgb(0xF7F6F2, 0.55))
        round(c, CGRect(x: 740, y: 332, width: 46, height: 360), 23, rgb(0x5FE0BE))
    }),
    // three sheets, the newest in front
    ("clipshelf", { c in
        base(c, top: 0x2B3A5C, bottom: 0x111829)
        round(c, CGRect(x: 356, y: 600, width: 312, height: 170), 44, rgb(0xF7F6F2, 0.30))
        round(c, CGRect(x: 310, y: 520, width: 404, height: 190), 48, rgb(0x93A0BD))
        round(c, CGRect(x: 262, y: 256, width: 500, height: 384), 56, white)
        round(c, CGRect(x: 336, y: 516, width: 352, height: 40), 20, rgb(0xF2B04A))
        round(c, CGRect(x: 336, y: 428, width: 352, height: 40), 20, rgb(0xC3C8D3))
        round(c, CGRect(x: 336, y: 340, width: 220, height: 40), 20, rgb(0xC3C8D3))
    }),
    // a sun that stays above the horizon
    ("stayup", { c in
        base(c, top: 0x54362F, bottom: 0x1F1311)
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 436, width: 1024, height: 588))
        c.setFillColor(rgb(0xFFC65C))
        c.fillEllipse(in: CGRect(x: 322, y: 246, width: 380, height: 380))
        c.restoreGState()
        round(c, CGRect(x: 226, y: 372, width: 572, height: 48), 24, white)
        round(c, CGRect(x: 342, y: 276, width: 340, height: 40), 20, rgb(0xF7F6F2, 0.45))
        for a in [-60, 0, 60] as [CGFloat] {
            c.saveGState()
            c.translateBy(x: 512, y: 436); c.rotate(by: a * .pi / 180)
            round(c, CGRect(x: -22, y: 258, width: 44, height: 92), 22, white)
            c.restoreGState()
        }
    }),
    // lines of text in a viewfinder, one of them caught
    ("grabtext", { c in
        base(c, top: 0x4A2A4C, bottom: 0x1C0F1E)
        c.setStrokeColor(white); c.setLineWidth(46); c.setLineCap(.round); c.setLineJoin(.round)
        for (x, y) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] as [(CGFloat, CGFloat)] {
            c.move(to: CGPoint(x: 512 + x * 150, y: 512 + y * 250))
            c.addArc(tangent1End: CGPoint(x: 512 + x * 250, y: 512 + y * 250), tangent2End: CGPoint(x: 512 + x * 250, y: 512 + y * 150), radius: 64)
            c.addLine(to: CGPoint(x: 512 + x * 250, y: 512 + y * 150))
        }
        c.strokePath()
        round(c, CGRect(x: 362, y: 588, width: 300, height: 44), 22, rgb(0xF7F6F2, 0.45))
        round(c, CGRect(x: 362, y: 490, width: 300, height: 44), 22, rgb(0xFF8FB8))
        round(c, CGRect(x: 362, y: 392, width: 190, height: 44), 22, rgb(0xF7F6F2, 0.45))
    }),
    // a drop, half of it in colour
    ("huepick", { c in
        base(c, top: 0x2F3038, bottom: 0x121317)
        let drop = CGMutablePath()
        drop.move(to: CGPoint(x: 512, y: 800))
        drop.addCurve(to: CGPoint(x: 712, y: 428), control1: CGPoint(x: 580, y: 690), control2: CGPoint(x: 712, y: 560))
        drop.addArc(center: CGPoint(x: 512, y: 428), radius: 200, startAngle: 0, endAngle: .pi, clockwise: true)
        drop.addCurve(to: CGPoint(x: 512, y: 800), control1: CGPoint(x: 312, y: 560), control2: CGPoint(x: 444, y: 690))
        drop.closeSubpath()
        c.saveGState()
        c.addPath(drop); c.clip()
        c.setFillColor(white); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        for (i, hex) in [0xFF6B5E, 0xFFC65C, 0x5FE0BE, 0x5B8CFF].enumerated() {
            c.setFillColor(rgb(hex)); c.fill(CGRect(x: 512, y: 660 - CGFloat(i) * 144, width: 300, height: i == 0 ? 300 : 145))
        }
        c.restoreGState()
    }),
    // down and up
    ("netmeter", { c in
        base(c, top: 0x1D3F63, bottom: 0x0A1726)
        func arrow(_ x: CGFloat, _ tip: CGFloat, _ tail: CGFloat, _ color: CGColor) {
            let d: CGFloat = tip < tail ? 110 : -110
            c.setStrokeColor(color); c.setLineWidth(60); c.setLineCap(.round); c.setLineJoin(.round)
            c.move(to: CGPoint(x: x, y: tail)); c.addLine(to: CGPoint(x: x, y: tip))
            c.move(to: CGPoint(x: x - 110, y: tip + d)); c.addLine(to: CGPoint(x: x, y: tip)); c.addLine(to: CGPoint(x: x + 110, y: tip + d))
            c.strokePath()
        }
        arrow(376, 300, 724, rgb(0x59D0FF))
        arrow(648, 724, 300, white)
    }),
    // three sliders, one of them moved
    ("finetune", { c in
        base(c, top: 0x34403A, bottom: 0x131815)
        for (y, x, hex) in [(660, 620, 0xF7F6F2), (512, 400, 0xA8D5A2), (364, 560, 0xF7F6F2)] as [(CGFloat, CGFloat, Int)] {
            round(c, CGRect(x: 262, y: y - 20, width: 500, height: 40), 20, rgb(0xF7F6F2, 0.28))
            c.setFillColor(rgb(hex)); c.fillEllipse(in: CGRect(x: x - 56, y: y - 56, width: 112, height: 112))
        }
    }),
]

// cells in the colours of the apps
func cell(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: CGColor) {
    let corners = (0..<6).map { i -> CGPoint in
        let a = CGFloat(i) * .pi / 3 + .pi / 2
        return CGPoint(x: x + size * cos(a), y: y + size * sin(a))
    }
    let p = CGMutablePath()
    p.move(to: CGPoint(x: (corners[5].x + corners[0].x) / 2, y: (corners[5].y + corners[0].y) / 2))
    for i in 0..<6 { p.addArc(tangent1End: corners[i], tangent2End: corners[(i + 1) % 6], radius: size * 0.26) }
    p.closeSubpath()
    c.addPath(p); c.setFillColor(color); c.fillPath()
}

let all: [(String, Draw)] = icons + [("combo", { c in
    base(c, top: 0x2A2B45, bottom: 0x0E0E1A)
    cell(c, 512, 512, 106, white)
    for (i, hex) in [0xFFC65C, 0xFF7A59, 0xFF8FB8, 0x8E7BFF, 0x59B8FF, 0x5FE0BE].enumerated() {
        let a = CGFloat(i) * .pi / 3
        cell(c, 512 + 204 * cos(a), 512 + 204 * sin(a), 106, rgb(hex))
    }
})]

func png(_ draw: Draw, _ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    c.interpolationQuality = .high
    c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    draw(c)
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
for (name, draw) in all {
    let set = fm.temporaryDirectory.appendingPathComponent("\(name)-\(ProcessInfo.processInfo.processIdentifier).iconset")
    try fm.createDirectory(at: set, withIntermediateDirectories: true)
    for s in [16, 32, 128, 256, 512] {
        try png(draw, s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
        try png(draw, s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    p.arguments = ["-c", "icns", set.path, "-o", root.appendingPathComponent("\(name)/AppIcon.icns").path]
    try p.run(); p.waitUntilExit()
    guard p.terminationStatus == 0 else { fatalError("iconutil failed for \(name)") }
    let docs = root.appendingPathComponent("\(name)/docs")
    try fm.createDirectory(at: docs, withIntermediateDirectories: true)
    try png(draw, 256).write(to: docs.appendingPathComponent("icon.png"))
    try png(draw, 128).write(to: root.appendingPathComponent("combo/Resources/icons/\(name).png"))
    print("\(name)/AppIcon.icns")
}

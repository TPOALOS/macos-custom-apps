import AppKit
import ComboCore

/// Draws the wallpapers of the looks. Everything is made here, in the size of the screen: no files are downloaded.
enum Wallpaper {
    static func cg(_ c: RGB, _ a: Double = 1) -> CGColor { CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: a) }

    static func render(_ look: Look, _ pattern: Backdrop, width: Int, height: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let W = CGFloat(width), H = CGFloat(height), u = min(W, H)
        var rnd = Seeded(look.id + "-" + pattern.rawValue)
        func r(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { lo + (hi - lo) * CGFloat(Double(rnd.next() % 1_000_000) / 1_000_000) }

        // the sky: from the top left to the bottom right
        let sky = CGGradient(colorsSpace: space, colors: look.sky.map { cg($0) } as CFArray, locations: nil)!
        c.drawLinearGradient(sky, start: CGPoint(x: 0, y: H), end: CGPoint(x: W * 0.35, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

        // light adds up on a dark sky; on a light one it stays a soft tint
        c.setBlendMode(look.dark ? .screen : .normal)
        func glow(_ at: CGPoint, _ radius: CGFloat, _ colour: RGB, _ alpha: Double) {
            let colour = look.dark ? colour : colour.mix(.white, 0.25)
            let fall: [Double] = [1, 0.78, 0.45, 0.18, 0.05, 0]       // close to a bell: no visible edge
            let g = CGGradient(colorsSpace: space, colors: fall.map { cg(colour, alpha * $0) } as CFArray, locations: [0, 0.2, 0.42, 0.65, 0.85, 1])!
            c.drawRadialGradient(g, startCenter: at, startRadius: 0, endCenter: at, endRadius: radius, options: [])
        }
        let soft = look.dark ? 1.25 : 0.75
        switch pattern {
        case .plain:
            break
        case .glow:
            glow(CGPoint(x: W * r(0.62, 0.82), y: H * r(0.55, 0.75)), u * 0.9, look.accent, 0.22 * soft)
            glow(CGPoint(x: W * r(0.08, 0.3), y: H * r(0.1, 0.3)), u * 0.7, look.oneColour ? look.accent.mix(look.sky[0], 0.4) : look.accent2, (look.oneColour ? 0.12 : 0.16) * soft)
        case .silk:
            // a ribbon of many fine threads that turns once over the screen, from the first colour to the second
            glow(CGPoint(x: W * r(0.62, 0.8), y: H * r(0.45, 0.65)), u * 0.95, look.accent, 0.16 * soft)
            glow(CGPoint(x: W * r(0.15, 0.35), y: H * r(0.2, 0.4)), u * 0.7, look.oneColour ? look.accent : look.accent2, 0.12 * soft)
            let a1 = r(0, .pi * 2), a2 = r(0, .pi * 2), threads = 110
            c.setLineWidth(max(1, u / 650))
            for i in 0..<threads {
                let t = CGFloat(i) / CGFloat(threads - 1)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -W * 0.05, y: H * (0.12 + 0.26 * t + 0.04 * sin(a1 + t * 3))))
                p.addCurve(to: CGPoint(x: W * 1.05, y: H * (0.50 + 0.30 * t + 0.05 * sin(a2 + t * 2.2))),
                           control1: CGPoint(x: W * 0.36, y: H * (0.95 - 0.30 * t)),
                           control2: CGPoint(x: W * 0.64, y: H * (0.05 + 0.40 * t)))
                c.addPath(p)
                let bell = Double(sin(.pi * t))
                let colour = look.dark ? look.accent.mix(look.accent2, Double(t)) : look.accent.mix(look.accent2, Double(t)).mix(look.sky[0], 0.2)
                c.setStrokeColor(cg(colour, (look.dark ? 0.13 : 0.10) * (0.25 + 0.75 * bell)))
                c.strokePath()
            }
        case .dunes:
            // a low sun behind hills, each hill nearer and deeper than the one behind it
            let sun = CGPoint(x: W * r(0.58, 0.76), y: H * r(0.38, 0.46))
            glow(sun, u * 0.85, look.accent, 0.30 * soft)
            glow(sun, u * 0.16, look.accent.mix(.white, 0.45), 0.55 * soft)
            c.setBlendMode(.normal)
            let far = look.sky.last!
            for i in 0..<4 {
                let t = Double(i) / 3
                let base = H * (0.40 - 0.10 * CGFloat(i)), amp = H * r(0.03, 0.06), k = r(0.8, 1.6), ph = r(0, .pi * 2)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: 0))
                for s in 0...96 {
                    let x = W * CGFloat(s) / 96
                    p.addLine(to: CGPoint(x: x, y: base + amp * sin(ph + k * .pi * 2 * x / W) + amp * 0.5 * sin(ph * 2.1 + k * 2.7 * .pi * 2 * x / W)))
                }
                p.addLine(to: CGPoint(x: W, y: 0))
                p.closeSubpath()
                let hue = look.accent.mix(look.accent2, t)
                let top = look.dark ? far.mix(hue, 0.30 - 0.18 * t).mix(.black, 0.10 + 0.25 * t)
                                    : far.mix(hue, 0.16 + 0.10 * t).mix(.white, 0.25 - 0.2 * t)
                let bottom = look.dark ? top.mix(.black, 0.45) : top.mix(hue, 0.12)
                c.saveGState()
                c.addPath(p)
                c.clip()
                let g = CGGradient(colorsSpace: space, colors: [cg(top), cg(bottom)] as CFArray, locations: nil)!
                c.drawLinearGradient(g, start: CGPoint(x: 0, y: base + amp), end: CGPoint(x: 0, y: 0), options: [])
                c.restoreGState()
            }
        case .orbs:
            for i in 0..<6 {
                // two colours take turns; one colour walks a little around its hue
                let hue = (i % 2 == 1 && !look.oneColour ? look.accent2 : look.accent).hsl
                let step = look.oneColour ? Double(i) * 18 - 45 : Double(i / 2) * 12 - 12
                var shifted = RGB(h: (hue.h + step + 360).truncatingRemainder(dividingBy: 360), s: min(0.75, hue.s), l: hue.l)
                if !look.dark { shifted = shifted.mix(.white, 0.35) }     // light looks keep light orbs, not grey stains
                glow(CGPoint(x: W * r(0.05, 0.95), y: H * r(0.05, 0.95)), u * r(0.25, 0.55), shifted, r(0.10, 0.22) * soft)
            }
        case .waves:
            glow(CGPoint(x: W * 0.75, y: H * 0.8), u * 0.8, look.accent, 0.10 * soft)
            if !look.oneColour { glow(CGPoint(x: W * 0.15, y: H * 0.35), u * 0.6, look.accent2, 0.08 * soft) }
            c.setBlendMode(.normal)
            for i in 0..<5 {
                let t = CGFloat(i) / 4
                let base = H * (0.42 - 0.085 * t), amp = H * r(0.04, 0.08), phase = r(0, .pi * 2), k = r(1.2, 2.2)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: 0))
                p.addLine(to: CGPoint(x: 0, y: base))
                let steps = 64
                for s in 0...steps {
                    let x = W * CGFloat(s) / CGFloat(steps)
                    p.addLine(to: CGPoint(x: x, y: base + amp * sin(phase + k * .pi * 2 * x / W) + amp * 0.35 * sin(phase * 1.7 + 2.3 * k * .pi * 2 * x / W)))
                }
                p.addLine(to: CGPoint(x: W, y: 0))
                p.closeSubpath()
                let colour = look.sky.last!.mix(look.accent.mix(look.accent2, Double(t)), 0.10 + 0.07 * Double(t)).mix(look.dark ? .black : .white, 0.10 * Double(t))
                c.addPath(p)
                c.setFillColor(cg(colour, 0.55 + 0.1 * Double(t)))
                c.fillPath()
            }
        case .mesh:
            // a few wide, soft fields of both colours that run into each other
            let colours = [look.accent, look.accent2, look.accent.mix(look.accent2, 0.5), look.oneColour ? look.accent.mix(look.sky[0], 0.5) : look.accent2.mix(look.sky[0], 0.3)]
            let spots = [CGPoint(x: W * r(0.70, 0.90), y: H * r(0.65, 0.90)), CGPoint(x: W * r(0.05, 0.30), y: H * r(0.05, 0.35)),
                         CGPoint(x: W * r(0.40, 0.60), y: H * r(0.35, 0.60)), CGPoint(x: W * r(0.10, 0.35), y: H * r(0.70, 0.95))]
            for (i, p) in spots.enumerated() {
                var colour = colours[i]
                if !look.dark { colour = colour.mix(.white, 0.25) }
                glow(p, u * r(0.75, 1.05), colour, (i == 2 ? 0.12 : 0.2) * soft)
            }
        case .rings:
            // thin circles round a point beyond the lower right corner; every fourth in the second colour
            glow(CGPoint(x: W * 0.85, y: H * 0.15), u * 0.9, look.accent, 0.10 * soft)
            let centre = CGPoint(x: W * r(0.82, 0.95), y: H * r(0.05, 0.2))
            c.setLineWidth(max(1, u / 800))
            for i in 1...40 {
                let radius = u * 0.06 * CGFloat(i) * (1 + 0.012 * CGFloat(i))
                c.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
                let fade = max(0.25, 1 - Double(i) / 48)
                c.setStrokeColor(cg(i % 4 == 0 ? look.accent2 : look.accent, (i % 4 == 0 ? 0.24 : 0.12) * soft * fade))
                c.strokePath()
            }
        case .lines:
            glow(CGPoint(x: W * 0.3, y: H * 0.65), u * 0.9, look.accent, 0.08 * soft)
            if !look.oneColour { glow(CGPoint(x: W * 0.8, y: H * 0.2), u * 0.6, look.accent2, 0.07 * soft) }
            // lines of equal height on a gentle, made-up landscape
            let cx = W * r(0.55, 0.7), cy = H * r(0.4, 0.6)
            let a1 = r(0, .pi * 2), a2 = r(0, .pi * 2)
            c.setLineWidth(max(1, u / 900))
            for level in 1...34 {
                let base = u * 0.035 * CGFloat(level)
                let p = CGMutablePath()
                for s in 0...240 {
                    let a = CGFloat(s) / 240 * .pi * 2
                    let rr = base * (1 + 0.16 * sin(3 * a + a1) + 0.08 * sin(5 * a + a2 + CGFloat(level) * 0.05))
                    let pt = CGPoint(x: cx + rr * cos(a) * 1.25, y: cy + rr * sin(a))
                    if s == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                c.addPath(p)
                c.setStrokeColor(cg(level % 5 == 0 ? look.accent2 : look.accent, (level % 5 == 0 ? 0.22 : 0.11) * soft))
                c.strokePath()
            }
        }
        c.setBlendMode(.normal)
        // darker edges, then a fine grain against the steps of a gradient
        let edge = CGGradient(colorsSpace: space, colors: [cg(.black, 0), cg(.black, look.dark ? 0.28 : 0.06)] as CFArray, locations: [0.55, 1])!
        c.drawRadialGradient(edge, startCenter: CGPoint(x: W / 2, y: H / 2), startRadius: 0, endCenter: CGPoint(x: W / 2, y: H / 2), endRadius: hypot(W, H) / 2, options: [])
        if let grain = grain(look) { c.draw(grain, in: CGRect(x: 0, y: 0, width: 192, height: 192), byTiling: true) }
        return c.makeImage()
    }

    private static func grain(_ look: Look) -> CGImage? {
        let n = 192
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var rnd = Seeded("grain")
        for i in 0..<(n * n) {
            let v = UInt8(rnd.next() % 256), a: UInt8 = look.dark ? 7 : 5
            px[i * 4] = UInt8(Int(v) * Int(a) / 255); px[i * 4 + 1] = px[i * 4]; px[i * 4 + 2] = px[i * 4]; px[i * 4 + 3] = a
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Writes a PNG. -> its URL.
    static func save(_ image: CGImage, to url: URL) throws {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Combo/Wallpapers", isDirectory: true)
    }
}

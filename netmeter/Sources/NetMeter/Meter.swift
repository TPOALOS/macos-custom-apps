import AppKit
import NetMeterCore

/// Draws the speeds. The picture always has the same size, so the other icons in the menu bar stay where they are.
struct Meter {
    var twoLines: Bool, down: Bool, up: Bool, bits: Bool, arrows: Bool

    private var small: Bool { twoLines && down && up }
    private var font: NSFont { .monospacedDigitSystemFont(ofSize: small ? 9 : 12, weight: small ? .medium : .regular) }
    private static let gap: CGFloat = 8

    private func line(_ arrow: String, _ bytes: Double) -> (String, String) { (arrows ? arrow : "", Traffic.text(bytes, bits: bits) + "/s") }
    private func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }
    private var arrowWidth: CGFloat { arrows ? ceil(max(width("\u{2193}"), width("\u{2191}"))) + 3 : 0 }
    private var textWidth: CGFloat { ceil(Traffic.widest(bits: bits).map { width($0 + "/s") }.max() ?? 0) }

    var size: NSSize {
        let one = arrowWidth + textWidth, both = down && up && !small
        return NSSize(width: both ? 2 * one + Self.gap : one, height: 22)
    }

    func image(down d: Double, up u: Double) -> NSImage {
        var lines: [(String, String)] = []
        if down { lines.append(line("\u{2193}", d)) }
        if up { lines.append(line("\u{2191}", u)) }
        let one = arrowWidth + textWidth, attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let size = size, small = small, w = textWidth, aw = arrowWidth
        let image = NSImage(size: size, flipped: false) { _ in
            for (i, l) in lines.enumerated() {
                let text = l.1 as NSString, s = text.size(withAttributes: attributes)
                let x = small ? 0 : CGFloat(i) * (one + Self.gap)
                let y = small ? (i == 0 ? size.height / 2 - 0.5 : size.height / 2 - s.height + 1.5) : (size.height - s.height) / 2
                (l.0 as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
                text.draw(at: NSPoint(x: x + aw + w - s.width, y: y), withAttributes: attributes)
            }
            return true
        }
        image.isTemplate = true                  // black or white, as the menu bar needs it
        return image
    }
}

/// A colour of the cover that can be seen on black.
public enum Accent {
    public struct Pixel: Equatable, Sendable {
        public let r: Double, g: Double, b: Double
        public init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
        var high: Double { max(r, g, b) }
        var saturation: Double { high > 0 ? (high - min(r, g, b)) / high : 0 }
    }

    /// Vivid pixels count more than grey ones. nil for a cover without colour.
    public static func pick(_ pixels: [Pixel]) -> Pixel? {
        var sum = (0.0, 0.0, 0.0), total = 0.0
        for p in pixels {
            let w = p.saturation * p.saturation * p.high
            sum = (sum.0 + p.r * w, sum.1 + p.g * w, sum.2 + p.b * w)
            total += w
        }
        guard !pixels.isEmpty, total / Double(pixels.count) > 0.02 else { return nil }
        let c = Pixel(sum.0 / total, sum.1 / total, sum.2 / total)
        let lift = 0.9 / c.high                                             // as bright as it gets, the same hue
        let l = Pixel(min(1, c.r * lift), min(1, c.g * lift), min(1, c.b * lift))
        let mix = 0.25                                                      // and a bit of white, for deep blue and red
        return Pixel(l.r + (1 - l.r) * mix, l.g + (1 - l.g) * mix, l.b + (1 - l.b) * mix)
    }
}

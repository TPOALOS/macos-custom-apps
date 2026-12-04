import Foundation

/// Cards to start with: the formulas a physics or maths course keeps coming back to.
public struct ReadyDeck: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subject: String
    public let symbol: String
    public let cards: [(front: String, back: String)]

    public static let all: [ReadyDeck] = [
        ReadyDeck(id: "mechanics", title: "Mechanics", subject: "Physics", symbol: "arrow.up.right", cards: [
            ("Velocity with constant acceleration", "v = v\u{2080} + a\u{B7}t"),
            ("Position with constant acceleration", "x = x\u{2080} + v\u{2080}\u{B7}t + \u{BD}\u{B7}a\u{B7}t\u{B2}"),
            ("Velocity without the time", "v\u{B2} = v\u{2080}\u{B2} + 2\u{B7}a\u{B7}\u{394}x"),
            ("Newton\u{2019}s second law", "\u{3A3}F = m\u{B7}a"),
            ("Weight", "W = m\u{B7}g, with g \u{2248} 9.81 m/s\u{B2}"),
            ("Kinetic energy", "E\u{2096} = \u{BD}\u{B7}m\u{B7}v\u{B2}"),
            ("Potential energy near the Earth", "E\u{209A} = m\u{B7}g\u{B7}h"),
            ("Work of a constant force", "W = F\u{B7}d\u{B7}cos \u{3B8}"),
            ("Power", "P = W / t"),
            ("Momentum", "p = m\u{B7}v"),
            ("Impulse", "J = F\u{B7}\u{394}t = \u{394}p"),
            ("Centripetal acceleration", "a = v\u{B2} / r"),
            ("Hooke\u{2019}s law", "F = \u{2212}k\u{B7}x"),
            ("Newton\u{2019}s law of gravitation", "F = G\u{B7}m\u{2081}\u{B7}m\u{2082} / r\u{B2}, with G \u{2248} 6.67\u{D7}10\u{207B}\u{B9}\u{B9} N\u{B7}m\u{B2}/kg\u{B2}"),
            ("Period of a pendulum (small swings)", "T = 2\u{3C0}\u{B7}\u{221A}(L / g)"),
        ]),
        ReadyDeck(id: "electricity", title: "Electricity and Magnetism", subject: "Physics", symbol: "bolt", cards: [
            ("Ohm\u{2019}s law", "V = I\u{B7}R"),
            ("Electric power", "P = V\u{B7}I = I\u{B2}\u{B7}R = V\u{B2} / R"),
            ("Charge and current", "Q = I\u{B7}t"),
            ("Coulomb\u{2019}s law", "F = k\u{B7}q\u{2081}\u{B7}q\u{2082} / r\u{B2}, with k \u{2248} 8.99\u{D7}10\u{2079} N\u{B7}m\u{B2}/C\u{B2}"),
            ("Field of a point charge", "E = k\u{B7}q / r\u{B2}"),
            ("Resistors in series", "R = R\u{2081} + R\u{2082} + \u{2026}"),
            ("Resistors in parallel", "1/R = 1/R\u{2081} + 1/R\u{2082} + \u{2026}"),
            ("Capacitance", "C = Q / V"),
            ("Energy in a capacitor", "E = \u{BD}\u{B7}C\u{B7}V\u{B2}"),
            ("Force on a moving charge", "F = q\u{B7}v\u{B7}B\u{B7}sin \u{3B8}"),
            ("Force on a wire with a current", "F = B\u{B7}I\u{B7}L\u{B7}sin \u{3B8}"),
            ("Faraday\u{2019}s law", "\u{3B5} = \u{2212}N\u{B7}\u{394}\u{3A6} / \u{394}t"),
        ]),
        ReadyDeck(id: "waves", title: "Waves and Light", subject: "Physics", symbol: "wave.3.right", cards: [
            ("Speed of a wave", "v = f\u{B7}\u{3BB}"),
            ("Period and frequency", "T = 1 / f"),
            ("Speed of light in a vacuum", "c \u{2248} 3.00\u{D7}10\u{2078} m/s"),
            ("Energy of a photon", "E = h\u{B7}f, with h \u{2248} 6.63\u{D7}10\u{207B}\u{B3}\u{2074} J\u{B7}s"),
            ("Refractive index", "n = c / v"),
            ("Snell\u{2019}s law", "n\u{2081}\u{B7}sin \u{3B8}\u{2081} = n\u{2082}\u{B7}sin \u{3B8}\u{2082}"),
            ("Thin lens", "1/f = 1/d\u{2092} + 1/d\u{1D62}"),
            ("Magnification of a lens", "m = \u{2212}d\u{1D62} / d\u{2092}"),
            ("Bright fringes of a double slit", "d\u{B7}sin \u{3B8} = m\u{B7}\u{3BB}"),
        ]),
        ReadyDeck(id: "derivatives", title: "Derivatives", subject: "Maths", symbol: "function", cards: [
            ("d/dx x\u{207F}", "n\u{B7}x\u{207F}\u{207B}\u{B9}"),
            ("d/dx e\u{2E3}", "e\u{2E3}"),
            ("d/dx a\u{2E3}", "a\u{2E3}\u{B7}ln a"),
            ("d/dx ln x", "1 / x"),
            ("d/dx sin x", "cos x"),
            ("d/dx cos x", "\u{2212}sin x"),
            ("d/dx tan x", "1 / cos\u{B2}x = sec\u{B2}x"),
            ("d/dx arctan x", "1 / (1 + x\u{B2})"),
            ("Product rule", "(f\u{B7}g)\u{2032} = f\u{2032}\u{B7}g + f\u{B7}g\u{2032}"),
            ("Quotient rule", "(f / g)\u{2032} = (f\u{2032}\u{B7}g \u{2212} f\u{B7}g\u{2032}) / g\u{B2}"),
            ("Chain rule", "(f(g(x)))\u{2032} = f\u{2032}(g(x))\u{B7}g\u{2032}(x)"),
        ]),
        ReadyDeck(id: "integrals", title: "Integrals", subject: "Maths", symbol: "sum", cards: [
            ("\u{222B} x\u{207F} dx  (n \u{2260} \u{2212}1)", "x\u{207F}\u{207A}\u{B9} / (n + 1) + C"),
            ("\u{222B} 1/x dx", "ln|x| + C"),
            ("\u{222B} e\u{2E3} dx", "e\u{2E3} + C"),
            ("\u{222B} a\u{2E3} dx", "a\u{2E3} / ln a + C"),
            ("\u{222B} sin x dx", "\u{2212}cos x + C"),
            ("\u{222B} cos x dx", "sin x + C"),
            ("\u{222B} sec\u{B2}x dx", "tan x + C"),
            ("\u{222B} 1/(1 + x\u{B2}) dx", "arctan x + C"),
            ("Integration by parts", "\u{222B} u dv = u\u{B7}v \u{2212} \u{222B} v du"),
            ("The fundamental theorem", "\u{222B}\u{2090}\u{1D47} f(x) dx = F(b) \u{2212} F(a), where F\u{2032} = f"),
        ]),
        ReadyDeck(id: "trigonometry", title: "Trigonometry", subject: "Maths", symbol: "triangle", cards: [
            ("sin\u{B2}x + cos\u{B2}x", "1"),
            ("tan x", "sin x / cos x"),
            ("sin 2x", "2\u{B7}sin x\u{B7}cos x"),
            ("cos 2x", "cos\u{B2}x \u{2212} sin\u{B2}x = 1 \u{2212} 2\u{B7}sin\u{B2}x"),
            ("sin(a \u{B1} b)", "sin a\u{B7}cos b \u{B1} cos a\u{B7}sin b"),
            ("cos(a \u{B1} b)", "cos a\u{B7}cos b \u{2213} sin a\u{B7}sin b"),
            ("Law of sines", "a / sin A = b / sin B = c / sin C"),
            ("Law of cosines", "c\u{B2} = a\u{B2} + b\u{B2} \u{2212} 2ab\u{B7}cos C"),
            ("sin 30\u{B0}, sin 45\u{B0}, sin 60\u{B0}", "1/2, \u{221A}2/2, \u{221A}3/2"),
            ("180\u{B0} in radians", "\u{3C0} rad"),
        ]),
    ]
}

extension Deck {
    /// Adds the cards of a ready deck that are not there yet. -> how many were added.
    @discardableResult
    public mutating func add(_ ready: ReadyDeck, now: Date) -> Int {
        let have = Set(cards.map { $0.subject.lowercased() + "\u{1F}" + $0.front.lowercased() })
        return ready.cards.filter { !have.contains(ready.subject.lowercased() + "\u{1F}" + $0.front.lowercased()) && add(front: $0.front, back: $0.back, subject: ready.subject, now: now) }.count
    }
}

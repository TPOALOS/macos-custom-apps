import Foundation

public enum CalcError: LocalizedError, Equatable {
    case empty, unexpected(String), unknown(String), parenthesis, undefined(String), reserved(String)
    public var errorDescription: String? {
        switch self {
        case .empty: "Nothing to calculate"
        case .unexpected(let s): "Unexpected \u{201C}\(s)\u{201D}"
        case .unknown(let s): "Unknown name \u{201C}\(s)\u{201D}"
        case .parenthesis: "A parenthesis is missing"
        case .undefined(let s): "Not defined: \(s)"
        case .reserved(let s): "\u{201C}\(s)\u{201D} is a constant or a function"
        }
    }
}

/// A calculator for school: functions, constants of physics, degrees or radians, and names for results.
public struct Calc {
    public struct Constant: Sendable {
        public let name: String, value: Double, unit: String, title: String
    }

    /// SI values, CODATA 2022. The first seven are exact.
    public static let constants = [
        Constant(name: "c", value: 299_792_458, unit: "m/s", title: "Speed of light"),
        Constant(name: "h", value: 6.626_070_15e-34, unit: "J s", title: "Planck constant"),
        Constant(name: "hbar", value: 6.626_070_15e-34 / (2 * .pi), unit: "J s", title: "Reduced Planck constant"),
        Constant(name: "qe", value: 1.602_176_634e-19, unit: "C", title: "Elementary charge"),
        Constant(name: "kB", value: 1.380_649e-23, unit: "J/K", title: "Boltzmann constant"),
        Constant(name: "NA", value: 6.022_140_76e23, unit: "1/mol", title: "Avogadro constant"),
        Constant(name: "R", value: 8.314_462_618_153_24, unit: "J/(mol K)", title: "Gas constant"),
        Constant(name: "g", value: 9.806_65, unit: "m/s\u{00B2}", title: "Standard gravity"),
        Constant(name: "G", value: 6.674_30e-11, unit: "m\u{00B3}/(kg s\u{00B2})", title: "Gravitational constant"),
        Constant(name: "eps0", value: 8.854_187_818_8e-12, unit: "F/m", title: "Vacuum permittivity"),
        Constant(name: "mu0", value: 1.256_637_061_27e-6, unit: "N/A\u{00B2}", title: "Vacuum permeability"),
        Constant(name: "me", value: 9.109_383_713_9e-31, unit: "kg", title: "Electron mass"),
        Constant(name: "mp", value: 1.672_621_925_95e-27, unit: "kg", title: "Proton mass"),
        Constant(name: "sigma", value: 5.670_374_419e-8, unit: "W/(m\u{00B2} K\u{2074})", title: "Stefan\u{2013}Boltzmann constant"),
    ]
    static let numbers: [String: Double] = ["pi": .pi, "e": M_E]

    static let functions: [String: (Double) -> Double] = [
        "sqrt": { $0.squareRoot() }, "cbrt": { cbrt($0) }, "ln": { log($0) }, "log": { log10($0) }, "log2": { log2($0) }, "exp": { exp($0) },
        "abs": { abs($0) }, "floor": { floor($0) }, "ceil": { ceil($0) }, "round": { $0.rounded() },
        "sinh": { sinh($0) }, "cosh": { cosh($0) }, "tanh": { tanh($0) },
    ]
    static let trig = ["sin", "cos", "tan"], inverse = ["asin", "acos", "atan"]
    public static var names: [String] { Array(functions.keys) + trig + inverse }

    public var degrees: Bool
    public private(set) var variables: [String: Double] = [:]
    public init(degrees: Bool = true) { self.degrees = degrees }

    /// `x = 2` gives a name to a result; every result is also `ans`.
    public mutating func run(_ line: String) throws -> (name: String?, value: Double) {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var name: String?
        if let r = text.range(of: #"^[A-Za-z_][A-Za-z0-9_]*\s*=(?!=)"#, options: .regularExpression) {
            let n = text[r].dropLast().trimmingCharacters(in: .whitespaces)
            if Self.numbers[n] != nil || Self.names.contains(n) || Self.constants.contains(where: { $0.name == n }) || n == "ans" { throw CalcError.reserved(n) }
            name = n
            text = String(text[r.upperBound...])
        }
        var p = Parser(tokens: try Self.tokens(text), calc: self)
        let v = try p.parse()
        guard v.isFinite else { throw CalcError.undefined(v.isNaN ? "the result is not a number" : "the result is infinite") }
        variables["ans"] = v
        if let name { variables[name] = v }
        return (name, v)
    }

    // MARK: reading

    enum Token: Equatable { case number(Double), name(String), op(Character) }

    static func tokens(_ s: String) throws -> [Token] {
        let t = s.replacingOccurrences(of: "\u{00D7}", with: "*").replacingOccurrences(of: "\u{00B7}", with: "*").replacingOccurrences(of: "\u{00F7}", with: "/")
            .replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: "\u{221A}", with: " sqrt ").replacingOccurrences(of: "\u{03C0}", with: " pi ")
            .replacingOccurrences(of: "**", with: "^")
        let c = Array(t)
        var out: [Token] = [], i = 0
        while i < c.count {
            let ch = c[i]
            if ch.isWhitespace { i += 1; continue }
            if ch.isASCII, ch.isNumber || ((ch == "." || ch == ",") && i + 1 < c.count && c[i + 1].isNumber) {
                var j = i, digits = ""
                while j < c.count, c[j].isASCII, c[j].isNumber || c[j] == "." || c[j] == "," { digits.append(c[j] == "," ? "." : c[j]); j += 1 }
                // 6.02e23 and 1e-9, but 2e alone is two times e
                if j < c.count, c[j] == "e" || c[j] == "E" {
                    var k = j + 1
                    if k < c.count, c[k] == "-" || c[k] == "+" { k += 1 }
                    if k < c.count, c[k].isASCII, c[k].isNumber {
                        while k < c.count, c[k].isASCII, c[k].isNumber { k += 1 }
                        digits += String(c[j..<k]).lowercased()
                        j = k
                    }
                }
                guard digits.filter({ $0 == "." }).count <= 1, let v = Double(digits) else { throw CalcError.unexpected(String(c[i..<j])) }
                out.append(.number(v))
                i = j
            } else if ch.isLetter || ch == "_" {
                var j = i
                while j < c.count, c[j].isLetter || c[j].isNumber || c[j] == "_" { j += 1 }
                out.append(.name(String(c[i..<j])))
                i = j
            } else if "+-*/^()!\u{00B0}%".contains(ch) {
                out.append(.op(ch))
                i += 1
            } else {
                throw CalcError.unexpected(String(ch))
            }
        }
        if out.isEmpty { throw CalcError.empty }
        return out
    }

    struct Parser {
        let tokens: [Token]
        let calc: Calc
        var at = 0

        init(tokens: [Token], calc: Calc) {
            self.tokens = tokens
            self.calc = calc
        }

        var next: Token? { at < tokens.count ? tokens[at] : nil }
        mutating func take() -> Token? { defer { at += 1 }; return next }

        mutating func parse() throws -> Double {
            let v = try sum()
            if let t = next { throw CalcError.unexpected(Self.text(t)) }
            return v
        }

        static func text(_ t: Token) -> String {
            switch t {
            case .number(let n): String(n)
            case .name(let s): s
            case .op(let c): String(c)
            }
        }

        mutating func sum() throws -> Double {
            var v = try product()
            while case .op(let o) = next, o == "+" || o == "-" {
                at += 1
                let r = try product()
                v = o == "+" ? v + r : v - r
            }
            return v
        }

        /// 2pi and 3(4 + 1) are products too.
        mutating func product() throws -> Double {
            var v = try signed()
            while true {
                if case .op(let o) = next, o == "*" || o == "/" {
                    at += 1
                    let r = try signed()
                    if o == "/", r == 0 { throw CalcError.undefined("division by zero") }
                    v = o == "*" ? v * r : v / r
                } else if let t = next, Self.starts(t) {
                    v *= try power()
                } else {
                    return v
                }
            }
        }

        static func starts(_ t: Token) -> Bool {
            switch t {
            case .number, .name: true
            case .op(let c): c == "("
            }
        }

        /// -2^2 is -4, as in mathematics.
        mutating func signed() throws -> Double {
            if case .op(let o) = next, o == "-" || o == "+" {
                at += 1
                let v = try signed()
                return o == "-" ? -v : v
            }
            return try power()
        }

        mutating func power() throws -> Double {
            let base = try postfix()
            guard case .op("^") = next else { return base }
            at += 1
            let e = try signed()                 // 2^3^2 is 2^9
            let v = pow(base, e)
            if v.isNaN { throw CalcError.undefined("a negative number to a broken power") }
            return v
        }

        mutating func postfix() throws -> Double {
            var v = try primary()
            while case .op(let o) = next, o == "!" || o == "\u{00B0}" || o == "%" {
                at += 1
                switch o {
                case "!": v = try Self.factorial(v)
                case "%": v /= 100
                default: v = calc.degrees ? v : v * .pi / 180          // 30° is an angle in degrees, whatever the mode
                }
            }
            return v
        }

        static func factorial(_ v: Double) throws -> Double {
            guard v >= 0, v == v.rounded(), v <= 170 else { throw CalcError.undefined("factorial of \(Calc.text(v, digits: 10))") }
            return (0..<Int(v)).reduce(1.0) { $0 * Double($1 + 1) }
        }

        mutating func primary() throws -> Double {
            guard let t = take() else { throw CalcError.unexpected("end") }
            switch t {
            case .number(let n): return n
            case .op("("):
                let v = try sum()
                guard case .op(")") = take() else { throw CalcError.parenthesis }
                return v
            case .op(let c): throw CalcError.unexpected(String(c))
            case .name(let n):
                if Calc.names.contains(n) {
                    // sin(30) and sin 30
                    let x: Double
                    if case .op("(") = next { x = try primary() } else { x = try power() }
                    return try calc.apply(n, x)
                }
                if let v = Calc.numbers[n] ?? Calc.constants.first(where: { $0.name == n })?.value ?? calc.variables[n] { return v }
                throw CalcError.unknown(n)
            }
        }
    }

    func apply(_ f: String, _ x: Double) throws -> Double {
        let toRad = degrees ? Double.pi / 180 : 1
        switch f {
        case "sin", "cos", "tan":
            if degrees {
                let r = x.truncatingRemainder(dividingBy: 360)
                // exact at the well-known angles, where the computer is a little off
                if r.truncatingRemainder(dividingBy: 90) == 0 {
                    let q = Int(((r / 90).rounded() + 4).truncatingRemainder(dividingBy: 4))
                    let s = [0.0, 1, 0, -1][q], co = [1.0, 0, -1, 0][q]
                    if f == "sin" { return s }
                    if f == "cos" { return co }
                    if co == 0 { throw CalcError.undefined("tan(\(Calc.text(x, digits: 10))\u{00B0})") }
                    return s / co
                }
            }
            let a = x * toRad
            let v = f == "sin" ? sin(a) : f == "cos" ? cos(a) : tan(a)
            return abs(v) < 1e-15 ? 0 : v
        case "asin", "acos":
            guard (-1...1).contains(x) else { throw CalcError.undefined("\(f)(\(Calc.text(x, digits: 10)))") }
            return (f == "asin" ? asin(x) : acos(x)) / toRad
        case "atan": return atan(x) / toRad
        default:
            if ["sqrt"].contains(f), x < 0 { throw CalcError.undefined("square root of a negative number") }
            if ["ln", "log", "log2"].contains(f), x <= 0 { throw CalcError.undefined("logarithm of \(Calc.text(x, digits: 10))") }
            return Calc.functions[f]!(x)
        }
    }

    // MARK: writing

    /// Plain, to be copied: 0.5, 1234.5678, 6.02214076e23.
    public static func text(_ x: Double, digits: Int = 10) -> String {
        guard x.isFinite else { return x.isNaN ? "NaN" : x > 0 ? "inf" : "-inf" }
        if x == 0 { return "0" }
        let d = min(15, max(3, digits)), a = abs(x)
        let posix = Locale(identifier: "en_US_POSIX")
        if a >= 1e-4, a < 1e12 {
            var s = String(format: "%.\(d)g", locale: posix, x).lowercased()     // with a locale the exponent is a capital E
            if s.contains("e") {                     // %g chose the exponent: write it out
                s = String(format: "%.\(max(0, d - 1 - Int(log10(a).rounded(.down))))f", locale: posix, x)
            }
            if s.contains(".") { s = s.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) }
            return s
        }
        let s = String(format: "%.\(d - 1)e", locale: posix, x).lowercased()
        let parts = s.split(separator: "e")
        var m = String(parts[0])
        if m.contains(".") { m = m.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) }
        guard parts.count == 2, let exponent = Int(parts[1]) else { return s }
        return m + "e" + String(exponent)
    }

    /// For reading: 6.02214076 × 10²³.
    public static func pretty(_ x: Double, digits: Int = 10) -> String {
        let s = text(x, digits: digits)
        guard let r = s.firstIndex(of: "e") else { return s }
        let sup: [Character: Character] = ["-": "\u{207B}", "0": "\u{2070}", "1": "\u{00B9}", "2": "\u{00B2}", "3": "\u{00B3}", "4": "\u{2074}", "5": "\u{2075}", "6": "\u{2076}", "7": "\u{2077}", "8": "\u{2078}", "9": "\u{2079}"]
        return s[..<r] + " \u{00D7} 10" + String(s[s.index(after: r)...].compactMap { sup[$0] })
    }
}

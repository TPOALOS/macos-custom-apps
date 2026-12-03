import SwiftUI

/// The friends that StudyPal can show. All of them are drawn with shapes only.
enum Friend: String, CaseIterable, Identifiable {
    case pip, cat, girl
    var id: String { rawValue }
    var name: String { ["pip": "Pip", "cat": "Mochi", "girl": "Hana"][rawValue]! }
    var kind: String { ["pip": "a sprout", "cat": "a cat", "girl": "a girl, drawn like an anime"][rawValue]! }

    /// The colour of Pip, the fur of Mochi, the hair of Hana.
    var colours: [(id: String, name: String, colour: Color)] {
        switch self {
        case .pip: [("mint", "Mint", Color(red: 0.62, green: 0.86, blue: 0.76)), ("peach", "Peach", Color(red: 1, green: 0.76, blue: 0.64)), ("lilac", "Lilac", Color(red: 0.78, green: 0.72, blue: 0.95)),
                    ("sky", "Sky", Color(red: 0.62, green: 0.8, blue: 0.97)), ("butter", "Butter", Color(red: 1, green: 0.88, blue: 0.56))]
        case .cat: [("ginger", "Ginger", Color(red: 0.96, green: 0.66, blue: 0.38)), ("grey", "Grey", Color(red: 0.66, green: 0.69, blue: 0.74)), ("black", "Black", Color(red: 0.24, green: 0.24, blue: 0.27)),
                    ("cream", "Cream", Color(red: 0.96, green: 0.89, blue: 0.77)), ("white", "White", Color(red: 0.97, green: 0.96, blue: 0.95))]
        case .girl: [("pink", "Pink", Color(red: 0.96, green: 0.66, blue: 0.76)), ("brown", "Brown", Color(red: 0.5, green: 0.33, blue: 0.24)), ("black", "Black", Color(red: 0.2, green: 0.2, blue: 0.26)),
                     ("blue", "Blue", Color(red: 0.45, green: 0.62, blue: 0.9)), ("lilac", "Lilac", Color(red: 0.7, green: 0.6, blue: 0.9))]
        }
    }

    func colour(_ id: String) -> Color { (colours.first { $0.id == id } ?? colours[0]).colour }
    /// The setting that keeps the colour of this friend.
    var colourKey: String { self == .pip ? "colour" : "colour.\(rawValue)" }
}

enum Mood: Equatable { case idle, reading, sleeping, happy }

struct FriendView: View {
    let friend: Friend
    let mood: Mood
    let colour: Color
    let size: CGFloat
    var blink = false

    var body: some View {
        Group {
            switch friend {
            case .pip: Pip(mood: mood, colour: colour, size: size, blink: blink)
            case .cat: Cat(mood: mood, colour: colour, size: size, blink: blink)
            case .girl: Girl(mood: mood, hair: colour, size: size, blink: blink)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(friend.name) \(mood == .reading ? "is reading" : mood == .sleeping ? "is sleeping" : mood == .happy ? "is happy" : "is waiting")")
    }
}

// MARK: parts every friend uses

struct Shadow: View {
    let s: CGFloat
    var body: some View { Ellipse().fill(.black.opacity(0.13)).frame(width: s * 0.62, height: s * 0.1).blur(radius: 2).offset(y: s * 0.43) }
}

struct Book: View {
    let s: CGFloat
    var body: some View {
        ZStack {
            HStack(spacing: s * 0.01) {
                RoundedRectangle(cornerRadius: s * 0.02).fill(.white).frame(width: s * 0.2, height: s * 0.16)
                RoundedRectangle(cornerRadius: s * 0.02).fill(.white).frame(width: s * 0.2, height: s * 0.16)
            }
            .padding(s * 0.02)
            .background(RoundedRectangle(cornerRadius: s * 0.03).fill(Color(red: 0.36, green: 0.45, blue: 0.62)))
            VStack(spacing: s * 0.025) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: s * 0.06) { ForEach(0..<2, id: \.self) { _ in Capsule().fill(Color(white: 0.75)).frame(width: s * 0.13, height: s * 0.012) } }
                }
            }
        }
    }
}

/// Eyes that blink, close to sleep and smile when happy.
struct Eyes: View {
    let mood: Mood
    let blink: Bool
    let s: CGFloat
    let ink: Color
    var width: CGFloat = 0.085, height: CGFloat = 0.13, gap: CGFloat = 0.2
    var iris: Color?

    var body: some View {
        HStack(spacing: s * gap) { eye; eye }
    }

    @ViewBuilder private var eye: some View {
        if mood == .happy {
            Arc(up: true).stroke(ink, style: StrokeStyle(lineWidth: s * 0.035, lineCap: .round)).frame(width: s * width * 1.3, height: s * 0.06)
        } else if mood == .sleeping || blink {
            Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round)).frame(width: s * width * 1.2, height: s * 0.04)
        } else if let iris {
            // large eyes, as anime draws them: a dark rim, a coloured iris, two lights
            ZStack {
                Ellipse().fill(ink)
                Ellipse().fill(LinearGradient(colors: [iris.blend(.black, by: 0.25), iris.blend(.white, by: 0.25)], startPoint: .top, endPoint: .bottom))
                    .frame(width: s * width * 0.86, height: s * height * 0.8).offset(y: s * height * 0.07)
                Circle().fill(.white).frame(width: s * width * 0.42).offset(x: s * width * 0.18, y: -s * height * 0.2)
                Circle().fill(.white.opacity(0.8)).frame(width: s * width * 0.2).offset(x: -s * width * 0.2, y: s * height * 0.25)
            }
            .frame(width: s * width, height: s * height)
            // a soft lash line, curved as the eye is
            .overlay(alignment: .top) { Arc(up: true).stroke(ink, style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round)).frame(width: s * width * 1.15, height: s * 0.03).offset(y: s * 0.012) }
        } else {
            Capsule().fill(ink).frame(width: s * width, height: s * height)
                .overlay(Circle().fill(.white).frame(width: s * 0.03).offset(x: s * 0.012, y: -s * height * 0.23))
        }
    }
}

struct Cheeks: View {
    let s: CGFloat
    var gap: CGFloat = 0.4
    var body: some View {
        HStack(spacing: s * gap) {
            ForEach(0..<2, id: \.self) { _ in Ellipse().fill(Color(red: 1, green: 0.55, blue: 0.6).opacity(0.45)).frame(width: s * 0.12, height: s * 0.07) }
        }
    }
}

// MARK: Mochi

struct Cat: View {
    let mood: Mood
    let colour: Color
    let size: CGFloat
    var blink = false
    private var s: CGFloat { size }

    /// Lines and eyes that can be seen on dark and on light fur.
    private var dark: Bool { NSColor(colour).usingColorSpace(.sRGB).map { $0.brightnessComponent < 0.4 } ?? false }
    private var ink: Color { dark ? Color(white: 0.92) : Color(white: 0.18) }
    private var edge: Color { colour.blend(.black, by: dark ? 0.0 : 0.2) }

    var body: some View {
        ZStack {
            Shadow(s: s)
            tail
            Ellipse().fill(colour).overlay(Ellipse().strokeBorder(edge, lineWidth: max(1, s * 0.02))).frame(width: s * 0.74, height: s * 0.5).offset(y: s * 0.2)
            ears.offset(y: -s * 0.31)
            head
            if mood == .reading { Book(s: s).offset(y: s * 0.32) }
            if mood == .sleeping { Zs().offset(x: s * 0.42, y: -s * 0.3) }
        }
        .frame(width: s * 1.2, height: s * 1.15)
    }

    private var tail: some View {
        Path { p in
            p.move(to: CGPoint(x: s * 0.86, y: s * 0.86))
            p.addCurve(to: CGPoint(x: s * 1.08, y: s * 0.42), control1: CGPoint(x: s * 1.12, y: s * 0.86), control2: CGPoint(x: s * 1.14, y: s * 0.6))
        }
        .stroke(colour, style: StrokeStyle(lineWidth: s * 0.1, lineCap: .round))
        .overlay(Path { p in
            p.move(to: CGPoint(x: s * 0.86, y: s * 0.86))
            p.addCurve(to: CGPoint(x: s * 1.08, y: s * 0.42), control1: CGPoint(x: s * 1.12, y: s * 0.86), control2: CGPoint(x: s * 1.14, y: s * 0.6))
        }.stroke(edge, style: StrokeStyle(lineWidth: max(1, s * 0.02), lineCap: .round)).opacity(0.6))
        .rotationEffect(.degrees(mood == .happy ? -10 : 0), anchor: UnitPoint(x: 0.72, y: 0.75))
        .frame(width: s * 1.2, height: s * 1.15)
    }

    private var ears: some View {
        HStack(spacing: s * 0.26) {
            ForEach([-1.0, 1.0], id: \.self) { side in
                ZStack {
                    Ear().fill(colour).overlay(Ear().stroke(edge, lineWidth: max(1, s * 0.02)))
                    Ear().fill(Color(red: 1, green: 0.7, blue: 0.75)).frame(width: s * 0.1, height: s * 0.1).offset(y: s * 0.025)
                }
                .frame(width: s * 0.2, height: s * 0.2)
                .rotationEffect(.degrees(side * 14))
            }
        }
    }

    private var head: some View {
        ZStack {
            Ellipse().fill(LinearGradient(colors: [colour.blend(.white, by: dark ? 0.1 : 0.25), colour], startPoint: .top, endPoint: .bottom))
                .overlay(Ellipse().strokeBorder(edge, lineWidth: max(1, s * 0.02)))
                .frame(width: s * 0.82, height: s * 0.66)
            // stripes of a tabby on the forehead
            HStack(spacing: s * 0.035) {
                ForEach(0..<3, id: \.self) { i in Capsule().fill(colour.blend(dark ? .white : .black, by: 0.18)).frame(width: s * 0.03, height: s * (i == 1 ? 0.1 : 0.07)) }
            }
            .offset(y: -s * 0.24)
            Eyes(mood: mood, blink: blink, s: s, ink: dark ? Color(red: 0.75, green: 0.85, blue: 0.35) : ink, width: 0.09, height: 0.11, gap: 0.22)
                .offset(y: -s * 0.02 + (mood == .reading ? s * 0.025 : 0))
            Cheeks(s: s, gap: 0.42).offset(y: s * 0.08)
            Ear().fill(Color(red: 0.95, green: 0.55, blue: 0.6)).frame(width: s * 0.06, height: s * 0.04).rotationEffect(.degrees(180)).offset(y: s * 0.06)
            mouth.offset(y: s * 0.11)
            whiskers
        }
    }

    @ViewBuilder private var mouth: some View {
        if mood == .happy {
            Capsule().fill(Color(red: 0.55, green: 0.18, blue: 0.22)).frame(width: s * 0.09, height: s * 0.07).offset(y: s * 0.01)
        } else {
            HStack(spacing: 0) {
                Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round)).frame(width: s * 0.06, height: s * 0.03)
                Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round)).frame(width: s * 0.06, height: s * 0.03)
            }
        }
    }

    private var whiskers: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            VStack(spacing: s * 0.035) {
                ForEach([-8.0, 0, 8], id: \.self) { a in Capsule().fill(ink.opacity(0.55)).frame(width: s * 0.17, height: max(0.8, s * 0.012)).rotationEffect(.degrees(a * side)) }
            }
            .offset(x: side * s * 0.4, y: s * 0.07)
        }
    }
}

struct Ear: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX + r.width * 0.15, y: r.minY + r.height * 0.2))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.maxX - r.width * 0.15, y: r.minY + r.height * 0.2))
        p.closeSubpath()
        return p
    }
}

// MARK: Hana

struct Girl: View {
    let mood: Mood
    let hair: Color
    let size: CGFloat
    var blink = false
    private var s: CGFloat { size }
    private let skin = Color(red: 1, green: 0.89, blue: 0.82)
    private let ink = Color(red: 0.24, green: 0.16, blue: 0.2)
    private var shade: Color { hair.blend(.black, by: 0.22) }

    var body: some View {
        ZStack {
            Shadow(s: s)
            // hair behind the head, down to the shoulders
            RoundedRectangle(cornerRadius: s * 0.3, style: .continuous).fill(shade).frame(width: s * 0.86, height: s * 0.78).offset(y: s * 0.02)
            buns
            body0.offset(y: s * 0.37)
            ZStack {
                Ellipse().fill(skin).frame(width: s * 0.68, height: s * 0.64).offset(y: s * 0.02)
                Eyes(mood: mood, blink: blink, s: s, ink: ink, width: 0.13, height: 0.17, gap: 0.13, iris: hair.blend(Color(red: 0.4, green: 0.25, blue: 0.2), by: 0.45))
                    .offset(y: s * 0.07 + (mood == .reading ? s * 0.02 : 0))
                Cheeks(s: s, gap: 0.36).offset(y: s * 0.17)
                mouth.offset(y: s * 0.21)
                Bangs().fill(LinearGradient(colors: [hair.blend(.white, by: 0.2), hair], startPoint: .top, endPoint: .bottom)).frame(width: s * 0.76, height: s * 0.42).offset(y: -s * 0.16)
                // locks beside the face
                HStack(spacing: s * 0.56) {
                    ForEach(0..<2, id: \.self) { _ in Capsule().fill(hair).frame(width: s * 0.1, height: s * 0.46) }
                }
                .offset(y: s * 0.06)
                clip.offset(x: s * 0.24, y: -s * 0.21)
            }
            if mood == .reading { Book(s: s).offset(y: s * 0.38) }
            if mood == .sleeping { Zs().offset(x: s * 0.44, y: -s * 0.3) }
        }
        .frame(width: s * 1.2, height: s * 1.15)
    }

    private var buns: some View {
        HStack(spacing: s * 0.46) {
            ForEach(0..<2, id: \.self) { _ in Circle().fill(hair).overlay(Circle().strokeBorder(shade, lineWidth: max(1, s * 0.015))).frame(width: s * 0.19) }
        }
        .offset(y: -s * 0.36)
    }

    /// A school jacket with a sailor collar and a bow.
    private var body0: some View {
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.1, style: .continuous).fill(Color(red: 0.27, green: 0.33, blue: 0.5)).frame(width: s * 0.5, height: s * 0.22)
            Ear().fill(.white).frame(width: s * 0.22, height: s * 0.1).rotationEffect(.degrees(180)).offset(y: -s * 0.06)
            HStack(spacing: 0) {
                Ear().fill(Color(red: 0.9, green: 0.36, blue: 0.4)).frame(width: s * 0.07, height: s * 0.06).rotationEffect(.degrees(-90))
                Ear().fill(Color(red: 0.9, green: 0.36, blue: 0.4)).frame(width: s * 0.07, height: s * 0.06).rotationEffect(.degrees(90))
            }
            .offset(y: -s * 0.03)
        }
    }

    private var clip: some View {
        ZStack {
            ForEach(0..<5, id: \.self) { i in
                Circle().fill(Color(red: 1, green: 0.95, blue: 0.7)).frame(width: s * 0.05).offset(y: -s * 0.03).rotationEffect(.degrees(Double(i) * 72))
            }
            Circle().fill(Color(red: 1, green: 0.72, blue: 0.4)).frame(width: s * 0.035)
        }
    }

    @ViewBuilder private var mouth: some View {
        switch mood {
        case .happy: Arc(up: false).fill(Color(red: 0.75, green: 0.3, blue: 0.35)).frame(width: s * 0.08, height: s * 0.035)
        case .sleeping: Circle().fill(ink.opacity(0.7)).frame(width: s * 0.03)
        default: Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.02, lineCap: .round)).frame(width: s * 0.06, height: s * 0.025)
        }
    }
}

/// Hair across the forehead, with a few points below.
struct Bangs: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX, y: r.minY + h * 0.75))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + h * 0.75), control: CGPoint(x: r.midX, y: r.minY - h * 0.75))
        // the points, from right to left
        let tips: [(CGFloat, CGFloat)] = [(0.9, 1.0), (0.78, 0.62), (0.66, 0.95), (0.52, 0.6), (0.4, 1.0), (0.27, 0.62), (0.14, 0.92), (0.05, 0.7)]
        for (x, y) in tips { p.addLine(to: CGPoint(x: r.minX + w * x, y: r.minY + h * y)) }
        p.closeSubpath()
        return p
    }
}

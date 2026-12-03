import AppKit
import SwiftUI

extension Color {
    /// The same as mix(with:by:), which needs macOS 15.
    func blend(_ other: Color, by f: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .gray, b = NSColor(other).usingColorSpace(.sRGB) ?? .gray
        return Color(nsColor: a.blended(withFraction: f, of: b) ?? a)
    }
}

/// Pip, the small friend of StudyPal. Drawn with shapes only.
struct Pip: View {
    enum Mood: Equatable { case idle, reading, sleeping, happy }
    let mood: Mood
    let colour: Color
    let size: CGFloat
    var blink = false

    private var s: CGFloat { size }
    private var eyesClosed: Bool { mood == .sleeping || blink }

    var body: some View {
        ZStack {
            Ellipse().fill(.black.opacity(0.13)).frame(width: s * 0.62, height: s * 0.1).blur(radius: 2).offset(y: s * 0.43)
            sprout.offset(y: -s * 0.43)
            body0
            face.offset(y: mood == .reading ? s * 0.04 : 0)
            if mood == .reading { book.offset(y: s * 0.3) }
            if mood == .sleeping { Zs().offset(x: s * 0.38, y: -s * 0.36) }
        }
        .frame(width: s * 1.2, height: s * 1.15)
        .accessibilityElement()
        .accessibilityLabel(["Pip", mood == .reading ? "is reading" : mood == .sleeping ? "is sleeping" : mood == .happy ? "is happy" : "is waiting"].joined(separator: " "))
    }

    private var body0: some View {
        Ellipse()
            .fill(LinearGradient(colors: [colour.blend(.white, by: 0.35), colour], startPoint: .top, endPoint: .bottom))
            .overlay(Ellipse().strokeBorder(colour.blend(.black, by: 0.18), lineWidth: max(1, s * 0.02)))
            .overlay(Ellipse().fill(.white.opacity(0.35)).frame(width: s * 0.22, height: s * 0.12).rotationEffect(.degrees(-25)).offset(x: -s * 0.2, y: -s * 0.24))
            .frame(width: s * 0.86, height: s * 0.78)
            .offset(y: s * 0.04)
    }

    private var sprout: some View {
        let green = Color(red: 0.42, green: 0.72, blue: 0.48)
        return ZStack {
            Capsule().fill(green).frame(width: s * 0.035, height: s * 0.13).offset(y: s * 0.03)
            Ellipse().fill(green).frame(width: s * 0.16, height: s * 0.08).rotationEffect(.degrees(-28)).offset(x: s * 0.075, y: -s * 0.03)
            Ellipse().fill(green.blend(.white, by: 0.2)).frame(width: s * 0.12, height: s * 0.065).rotationEffect(.degrees(30)).offset(x: -s * 0.06, y: -s * 0.01)
        }
        .rotationEffect(.degrees(mood == .happy ? 12 : 0), anchor: .bottom)
    }

    private var ink: Color { Color(white: 0.16) }

    private var face: some View {
        ZStack {
            HStack(spacing: s * 0.2) { eye; eye }.offset(y: -s * 0.02 + (mood == .reading ? s * 0.025 : 0))
            HStack(spacing: s * 0.4) {
                Ellipse().fill(Color(red: 1, green: 0.55, blue: 0.6).opacity(0.45)).frame(width: s * 0.12, height: s * 0.07)
                Ellipse().fill(Color(red: 1, green: 0.55, blue: 0.6).opacity(0.45)).frame(width: s * 0.12, height: s * 0.07)
            }
            .offset(y: s * 0.08)
            mouth.offset(y: s * 0.1)
        }
    }

    @ViewBuilder private var eye: some View {
        if mood == .happy {
            Arc(up: true).stroke(ink, style: StrokeStyle(lineWidth: s * 0.035, lineCap: .round)).frame(width: s * 0.11, height: s * 0.06)
        } else if eyesClosed {
            Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round)).frame(width: s * 0.1, height: s * 0.04)
        } else {
            Capsule().fill(ink).frame(width: s * 0.085, height: s * 0.13)
                .overlay(Circle().fill(.white).frame(width: s * 0.03).offset(x: s * 0.012, y: -s * 0.03))
        }
    }

    @ViewBuilder private var mouth: some View {
        switch mood {
        case .happy: Capsule().fill(Color(red: 0.55, green: 0.18, blue: 0.22)).frame(width: s * 0.12, height: s * 0.08)
        case .sleeping: Circle().fill(ink.opacity(0.8)).frame(width: s * 0.04)
        default: Arc(up: false).stroke(ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round)).frame(width: s * 0.1, height: s * 0.04)
        }
    }

    private var book: some View {
        ZStack {
            HStack(spacing: s * 0.01) {
                RoundedRectangle(cornerRadius: s * 0.02).fill(.white).frame(width: s * 0.2, height: s * 0.16)
                RoundedRectangle(cornerRadius: s * 0.02).fill(.white).frame(width: s * 0.2, height: s * 0.16)
            }
            .padding(s * 0.02)
            .background(RoundedRectangle(cornerRadius: s * 0.03).fill(Color(red: 0.36, green: 0.45, blue: 0.62)))
            VStack(spacing: s * 0.025) { ForEach(0..<3, id: \.self) { _ in HStack(spacing: s * 0.06) { line; line } } }
        }
    }

    private var line: some View { Capsule().fill(Color(white: 0.75)).frame(width: s * 0.13, height: s * 0.012) }
}

/// A curve: a smile below, a happy eye above.
struct Arc: Shape {
    let up: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: up ? r.maxY : r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: up ? r.maxY : r.minY), control: CGPoint(x: r.midX, y: up ? r.minY - r.height : r.maxY + r.height))
        return p
    }
}

/// Small z that rise while Pip sleeps.
struct Zs: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: still)) { t in
            let p = still ? 0.5 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
            ZStack {
                ForEach(0..<2, id: \.self) { i in
                    let q = (p + Double(i) / 2).truncatingRemainder(dividingBy: 1)
                    Text("z").font(.system(size: 9 + 5 * q, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(white: 0.45).opacity(1 - q))
                        .offset(x: 6 * q, y: -16 * q)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

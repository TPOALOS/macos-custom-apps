import NotchPlayCore
import SwiftUI

@MainActor
final class IslandState: ObservableObject {
    @Published var open = false
    @Published var shown = false
    @Published var layout: IslandLayout
    init(layout: IslandLayout) { self.layout = layout }
}

/// Meets the edge of the screen with a small curve outwards, as the notch does; round below.
struct IslandShape: Shape {
    var radius: CGFloat
    var flare: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, flare) }
        set { (radius, flare) = (newValue.first, newValue.second) }
    }

    func path(in r: CGRect) -> Path {
        let f = max(0, flare), k = max(0, min(radius, (r.height - f) / 2, r.width / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX - f, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + f), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - k))
        p.addQuadCurve(to: CGPoint(x: r.minX + k, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - k), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + f))
        p.addQuadCurve(to: CGPoint(x: r.maxX + f, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// The moving bars. Core Animation moves them, at the rate of the screen and without work for the app.
struct Bars: NSViewRepresentable {
    let moving: Bool
    let colour: NSColor

    final class BarsView: NSView {
        private let bars = (0..<4).map { _ in CALayer() }
        private var moving: Bool?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            bars.forEach { layer?.addSublayer($0) }
        }

        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, b) in bars.enumerated() {
                b.bounds = CGRect(x: 0, y: 0, width: 2.5, height: 12)
                b.cornerRadius = 1.25
                b.position = CGPoint(x: bounds.midX + (CGFloat(i) - 1.5) * 4.5, y: bounds.midY)
            }
            CATransaction.commit()
        }

        // layers lose their animations when the window goes away
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let m = moving
            moving = nil
            if let m { set(moving: m) }
        }

        func set(moving new: Bool) {
            guard new != moving else { return }
            moving = new
            for (i, b) in bars.enumerated() {
                b.removeAllAnimations()
                b.transform = CATransform3DMakeScale(1, 0.28, 1)
                guard new else { continue }
                let a = CABasicAnimation(keyPath: "transform.scale.y")
                a.fromValue = 0.25
                a.toValue = [0.8, 1, 0.7, 0.9][i]
                a.duration = [0.42, 0.31, 0.53, 0.37][i]
                a.timeOffset = Double(i) * 0.17
                a.autoreverses = true
                a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                a.isRemovedOnCompletion = false
                b.add(a, forKey: "move")
            }
        }

        func set(colour: NSColor) { bars.forEach { $0.backgroundColor = colour.cgColor } }
    }

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ v: BarsView, context: Context) {
        v.set(moving: moving)
        v.set(colour: colour)
    }
}

struct Cover: View {
    let image: CGImage?
    let size: CGFloat

    var body: some View {
        ZStack {
            Color(white: 0.16)
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill().transition(.opacity)
            } else {
                Image(systemName: "music.note").font(.system(size: 40)).foregroundStyle(.white.opacity(0.6)).scaleEffect(size / 88).transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.16, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct IslandView: View {
    @ObservedObject var now: NowPlaying
    @ObservedObject var state: IslandState
    @AppStorage private var bars: Bool
    @AppStorage private var cover: Bool
    @AppStorage private var title: Bool
    @AppStorage private var tint: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Kept while the island goes away, so that it does not go away empty.
    @State private var last: Track?

    init(now: NowPlaying, state: IslandState, store: UserDefaults) {
        (self.now, self.state) = (now, state)
        _bars = AppStorage(wrappedValue: true, "bars", store: store)
        _cover = AppStorage(wrappedValue: true, "cover", store: store)
        _title = AppStorage(wrappedValue: true, "title", store: store)
        _tint = AppStorage(wrappedValue: "cover", "tint", store: store)
    }

    private var l: IslandLayout { state.layout }
    private var accent: Color {
        guard tint == "cover", let a = now.artwork?.accent else { return .white }
        return Color(.sRGB, red: a.r, green: a.g, blue: a.b)
    }

    var body: some View {
        let t = now.track ?? last
        let open = state.open && state.shown
        let size = open ? l.open.size : state.shown ? l.closed.size : CGSize(width: l.notch.width, height: l.notch.height)
        let shape = IslandShape(radius: open ? 24 : 10, flare: state.shown ? IslandLayout.flare : 0)
        ZStack(alignment: .top) {
            shape.fill(.black)
            if let t {
                ZStack(alignment: .top) {
                    closedBody(t).opacity(open ? 0 : 1)
                    openBody(t, open)
                        .frame(width: l.open.width, height: l.open.height - l.notch.height)
                        .padding(.top, l.notch.height)
                        .opacity(open ? 1 : 0)
                        .blur(radius: open || reduceMotion ? 0 : 6)
                        .allowsHitTesting(open)
                        .accessibilityHidden(!open)
                    if cover || open { movingCover(open) }
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .opacity(state.shown ? 1 : 0)
                .clipShape(shape)
            }
        }
        .frame(width: size.width, height: size.height)
        .opacity(state.shown || l.hasNotch ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .onChange(of: now.track, initial: true) { if let t = now.track { last = t } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: now.artwork?.image)
    }

    /// One cover that travels between its two places.
    private func movingCover(_ open: Bool) -> some View {
        let small = max(14, l.notch.height - 8), big = 88 * l.scale
        let size = open ? big : small
        let width = open ? l.open.width : l.closed.width
        let x = open ? 20 * l.scale + big / 2 : IslandLayout.wing / 2 + 2
        let y = open ? l.notch.height + (l.open.height - l.notch.height) / 2 : l.notch.height / 2
        return Cover(image: now.artwork?.image, size: size)
            .frame(width: width, height: (y + size / 2), alignment: .bottomLeading)
            .offset(x: x - size / 2)
            .transition(.opacity)
    }

    private func closedBody(_ t: Track) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: IslandLayout.wing)
            Group {
                if !l.hasNotch, title {
                    Text(t.title).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.tail).foregroundStyle(.white.opacity(t.playing ? 0.9 : 0.5))
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity)
            Group {
                if bars { Bars(moving: t.playing && state.shown && !reduceMotion, colour: NSColor(accent).withAlphaComponent(t.playing ? 0.95 : 0.45)) } else { Color.clear }
            }
            .frame(width: IslandLayout.wing)
        }
        .frame(width: l.closed.width, height: l.notch.height)
        .accessibilityElement()
        .accessibilityLabel("\(t.title), \(t.artist), \(t.playing ? "playing" : "paused")")
        .accessibilityHidden(state.open)
    }

    private func openBody(_ t: Track, _ open: Bool) -> some View {
        let s = l.scale
        return VStack(alignment: .leading, spacing: 2 * s) {
            Text(t.title).font(.system(size: 14 * s, weight: .semibold)).lineLimit(1).truncationMode(.tail).help(t.title)
            Text(t.artist.isEmpty ? t.album : t.artist).font(.system(size: 12 * s)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            Spacer(minLength: 2)
            if now.canControl {
                TimelineView(.animation(minimumInterval: 0.2, paused: !open || !t.playing)) { c in progress(t, t.playing ? c.date : Date()) }
            } else {
                Text("Allow control of \(t.player.name) in System Settings, Privacy, Automation")
                    .font(.system(size: 10 * s)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 18 * s) {
                button("backward.fill", "Previous", .previous)
                button(t.playing ? "pause.fill" : "play.fill", t.playing ? "Pause" : "Play", .playPause, size: 19)
                button("forward.fill", "Next", .next)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 2 * s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .padding(.leading, (20 + 88 + 14) * s)
        .padding(.trailing, 20 * s)
        .padding(.vertical, 18 * s)
    }

    private func progress(_ t: Track, _ date: Date) -> some View {
        let p = t.progress(at: date) ?? 0
        return HStack(spacing: 8) {
            Text(t.position(at: date).map(Parser.clock) ?? "–:––")
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(accent.opacity(0.95)).frame(width: max(4, g.size.width * p)).opacity(p > 0 ? 1 : 0)
                }
            }
            .frame(height: 4)
            Text(t.duration > 0 ? Parser.clock(t.duration) : "–:––")
        }
        .transaction { $0.animation = nil }          // the digits must not fade into each other
        .font(.system(size: 10 * l.scale).monospacedDigit())
        .foregroundStyle(.white.opacity(0.65))
        .accessibilityElement(children: .combine)
    }

    private func button(_ symbol: String, _ label: String, _ c: Scripts.Command, size: CGFloat = 14) -> some View {
        Button { now.send(c) } label: {
            Image(systemName: symbol)
                .font(.system(size: size * l.scale))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34 * l.scale, height: 26 * l.scale)
        }
        .buttonStyle(IslandButton())
        .accessibilityLabel(label)
        .help(label)
    }
}

struct IslandButton: ButtonStyle {
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(configuration.isPressed ? 0.22 : over ? 0.12 : 0)))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .contentShape(Rectangle())
            .onHover { over = $0 }
            .animation(.smooth(duration: 0.15), value: over)
            .animation(.smooth(duration: 0.12), value: configuration.isPressed)
    }
}

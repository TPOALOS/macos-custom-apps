import NotchPlayCore
import SwiftUI

@MainActor
final class IslandState: ObservableObject {
    @Published var open = false
    @Published var layout: IslandLayout
    init(layout: IslandLayout) { self.layout = layout }
}

/// Square at the top, where it meets the edge of the screen, round below.
struct IslandShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in r: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).path(in: r)
    }
}

struct Bars: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !playing || reduceMotion)) { c in
            let t = c.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let level = playing && !reduceMotion ? 0.5 + 0.5 * sin(t * (5 + Double(i) * 1.3) + Double(i) * 1.7) : 0.2
                    Capsule().frame(width: 2.5, height: 3 + 9 * level)
                }
            }
            .frame(height: 13)
        }
        .foregroundStyle(.white.opacity(playing ? 0.9 : 0.45))
        .accessibilityHidden(true)
    }
}

struct Cover: View {
    let image: NSImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.12)
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.white.opacity(0.6))
                }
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

    var body: some View {
        let notch = state.layout.notch
        VStack(spacing: 0) {
            if let track = now.track {
                ZStack(alignment: .top) {
                    IslandShape(radius: state.open ? 22 : 9).fill(.black)
                    if state.open { openBody(track).padding(.top, notch.height).transition(.opacity) } else { closedBody(track) }
                }
                .frame(width: state.open ? state.layout.open.width : state.layout.closed.width,
                       height: state.open ? state.layout.open.height : state.layout.closed.height)
                .environment(\.colorScheme, .dark)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private func closedBody(_ t: Track) -> some View {
        HStack {
            Cover(image: now.artwork, size: max(14, state.layout.notch.height - 7)).frame(width: IslandLayout.wing)
            Spacer(minLength: 0)
            Bars(playing: t.playing).frame(width: IslandLayout.wing)
        }
        .frame(height: state.layout.notch.height)
        .accessibilityElement()
        .accessibilityLabel("\(t.title), \(t.artist), \(t.playing ? "playing" : "paused")")
    }

    private func openBody(_ t: Track) -> some View {
        HStack(spacing: 14) {
            Cover(image: now.artwork, size: 88)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                Text(t.artist.isEmpty ? t.album : t.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 1)) { c in progress(t, c.date) }
                HStack(spacing: 22) {
                    button("backward.fill", "Previous", .previous)
                    button(t.playing ? "pause.fill" : "play.fill", t.playing ? "Pause" : "Play", .playPause, size: 19)
                    button("forward.fill", "Next", .next)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
                if !now.canControl {
                    Text("Allow control of \(t.player.name) in System Settings, Privacy, Automation")
                        .font(.system(size: 9)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func progress(_ t: Track, _ date: Date) -> some View {
        let p = t.progress(at: date)
        HStack(spacing: 8) {
            Text(t.position(at: date).map(Parser.clock) ?? "–:––")
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(.white.opacity(0.85)).frame(width: g.size.width * (p ?? 0))
                }
            }
            .frame(height: 4)
            Text(t.duration > 0 ? Parser.clock(t.duration) : "–:––")
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(.white.opacity(0.65))
        .accessibilityElement(children: .combine)
    }

    private func button(_ symbol: String, _ label: String, _ c: Scripts.Command, size: CGFloat = 14) -> some View {
        Button { now.send(c) } label: {
            Image(systemName: symbol).font(.system(size: size)).frame(width: 28, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

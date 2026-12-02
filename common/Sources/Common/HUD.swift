import AppKit
import SwiftUI

/// A short message over everything, which takes no clicks and never the keyboard.
@MainActor
public final class HUD {
    public enum Icon: Equatable { case none, symbol(String), colour(Double, Double, Double), level }
    public enum Place: String, CaseIterable, Sendable { case bottom, top }

    final class Model: ObservableObject {
        @Published var text = ""
        @Published var icon = Icon.none
        @Published var level = 0.0
        @Published var visible = false
        @Published var place = Place.bottom
    }

    static let size = CGSize(width: 560, height: 130)
    let model = Model()
    private var panel: NSPanel?
    private var turn = 0

    public init() {}

    public func show(_ text: String, icon: Icon = .none, place: Place = .bottom, for seconds: TimeInterval? = nil) {
        turn += 1
        let mine = turn
        model.text = text
        model.icon = icon
        model.place = place
        if icon != .level { model.level = 0 }
        present()
        if let seconds {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if self?.turn == mine { self?.hide() } }
        }
    }

    public func level(_ v: Double) { model.level = v }

    public func hide() {
        turn += 1
        let mine = turn
        guard model.visible else { return }
        withAnimation(Self.animation) { model.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in if self?.turn == mine { self?.panel?.orderOut(nil) } }
    }

    private static var animation: Animation? { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .smooth(duration: 0.25) }

    private func present() {
        let p = panel ?? make()
        panel = p
        if !model.visible {
            let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
            if let f = screen?.visibleFrame {
                p.setFrameOrigin(NSPoint(x: f.midX - Self.size.width / 2, y: model.place == .bottom ? f.minY + 24 : f.maxY - Self.size.height - 8))
            }
            p.orderFrontRegardless()
            withAnimation(Self.animation) { model.visible = true }
        }
    }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false                      // drawn by the view; the one of the window would keep an old outline
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        let v = NSHostingView(rootView: HUDView(model: model))
        v.sizingOptions = []
        p.contentView = v
        return p
    }
}

struct HUDView: View {
    @ObservedObject var model: HUD.Model
    @AppStorage("theme.look", store: .standard) private var look = "system"
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { look == "system" ? scheme == .dark : look == "dark" }
    private var ink: Color { dark ? .white : Color(white: 0.12) }

    var body: some View {
        HStack(spacing: 12) {
            switch model.icon {
            case .none: EmptyView()
            case .symbol(let s): Image(systemName: s).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.colour(dark: dark))
            case .colour(let r, let g, let b):
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(.sRGB, red: r, green: g, blue: b))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ink.opacity(0.3)))
                    .frame(width: 26, height: 26)
            case .level: Level(value: model.level).foregroundStyle(Theme.colour(dark: dark))
            }
            Text(model.text).font(.system(size: 14, weight: .medium)).lineLimit(2).truncationMode(.head).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(white: dark ? 0.13 : 0.98).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(ink.opacity(0.1)))
        .shadow(color: .black.opacity(dark ? 0.28 : 0.16), radius: 12, y: 4)
        .frame(maxWidth: HUD.size.width - 48)
        .scaleEffect(model.visible ? 1 : 0.94)
        .opacity(model.visible ? 1 : 0)
        .frame(width: HUD.size.width, height: HUD.size.height, alignment: model.place == .bottom ? .bottom : .top)
        .padding(model.place == .bottom ? .bottom : .top, 0)
        .offset(y: model.place == .bottom ? -22 : 22)
    }
}

/// Five bars that follow the loudness.
struct Level: View {
    let value: Double
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                Capsule().frame(width: 3, height: 4 + 18 * value * [0.55, 0.85, 1, 0.8, 0.5][i])
            }
        }
        .frame(width: 28, height: 24)
        .animation(.smooth(duration: 0.14), value: value)
        .accessibilityHidden(true)
    }
}

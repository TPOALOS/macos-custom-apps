import CoreGraphics

/// Places for a window. Coordinates are those of windows: the origin is at the top left of the main screen.
public enum Snap: String, CaseIterable, Sendable {
    case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight, fill, centre, screen, restore

    public var title: String {
        switch self {
        case .left: "Left half"
        case .right: "Right half"
        case .top: "Top half"
        case .bottom: "Bottom half"
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        case .fill: "Fill the screen"
        case .centre: "Centre"
        case .screen: "Next screen"
        case .restore: "As it was"
        }
    }

    /// Half, a third, two thirds: for a half that is chosen again.
    static let shares: [CGFloat] = [1.0 / 2, 1.0 / 3, 2.0 / 3]

    /// nil for the places that do not only depend on the screen.
    public func frame(in area: CGRect, window: CGRect, gap: CGFloat = 0, turn: Int = 0) -> CGRect? {
        let g = max(0, min(gap, min(area.width, area.height) / 8)), a = area.insetBy(dx: g, dy: g)
        let share = Self.shares[((turn % Self.shares.count) + Self.shares.count) % Self.shares.count]
        // two windows side by side share one gap
        func cut(_ length: CGFloat, _ s: CGFloat) -> CGFloat { ((length - g) * s).rounded() }
        let w = cut(a.width, share), h = cut(a.height, share), hw = cut(a.width, 0.5), hh = cut(a.height, 0.5)
        switch self {
        case .left: return CGRect(x: a.minX, y: a.minY, width: w, height: a.height)
        case .right: return CGRect(x: a.maxX - w, y: a.minY, width: w, height: a.height)
        case .top: return CGRect(x: a.minX, y: a.minY, width: a.width, height: h)
        case .bottom: return CGRect(x: a.minX, y: a.maxY - h, width: a.width, height: h)
        case .topLeft: return CGRect(x: a.minX, y: a.minY, width: hw, height: hh)
        case .topRight: return CGRect(x: a.maxX - hw, y: a.minY, width: hw, height: hh)
        case .bottomLeft: return CGRect(x: a.minX, y: a.maxY - hh, width: hw, height: hh)
        case .bottomRight: return CGRect(x: a.maxX - hw, y: a.maxY - hh, width: hw, height: hh)
        case .fill: return a
        case .centre:
            let s = CGSize(width: min(window.width, a.width), height: min(window.height, a.height))
            return CGRect(x: (a.midX - s.width / 2).rounded(), y: (a.midY - s.height / 2).rounded(), width: s.width, height: s.height)
        case .screen, .restore: return nil
        }
    }

    public var isHalf: Bool { [.left, .right, .top, .bottom].contains(self) }
}

public enum Screens {
    /// AppKit counts from the bottom left of the main screen, windows from its top left.
    public static func flip(_ r: CGRect, mainHeight: CGFloat) -> CGRect { CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height) }

    /// The screen that shows most of the window.
    public static func index(of window: CGRect, in areas: [CGRect]) -> Int? {
        let shown = areas.map { a -> CGFloat in
            let i = a.intersection(window)
            return i.isNull ? 0 : i.width * i.height
        }
        guard let most = shown.max(), most > 0 else { return areas.isEmpty ? nil : 0 }
        return shown.firstIndex(of: most)
    }

    /// The same place on another screen, in proportion, and never larger than it.
    public static func move(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect {
        guard from.width > 0, from.height > 0 else { return to }
        let w = min(to.width, window.width), h = min(to.height, window.height)
        let x = to.minX + (window.minX - from.minX) / from.width * to.width, y = to.minY + (window.minY - from.minY) / from.height * to.height
        return CGRect(x: min(max(x, to.minX), to.maxX - w).rounded(), y: min(max(y, to.minY), to.maxY - h).rounded(), width: w, height: h)
    }
}

import CoreGraphics

public enum IslandSize: String, CaseIterable, Sendable {
    case small, regular, large
    public var scale: CGFloat { self == .small ? 0.88 : self == .large ? 1.2 : 1 }
}

/// Where the island goes. Coordinates are AppKit screen coordinates (origin bottom left).
public struct IslandLayout: Equatable, Sendable {
    public static let wing: CGFloat = 38
    public static let openSize = CGSize(width: 380, height: 128)        // without the notch height
    /// The island widens towards the edge of the screen, like the notch itself.
    public static let flare: CGFloat = 7
    /// Room around the open island in its window.
    public static let margin: CGFloat = 16
    public let notch: CGRect
    public let hasNotch: Bool
    public let scale: CGFloat

    public init(screen: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?, menuBarHeight: CGFloat, size: IslandSize = .regular) {
        scale = size.scale
        if safeTop > 0, let left, let right, right.minX > left.maxX {
            notch = CGRect(x: left.maxX, y: screen.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
            hasNotch = true
        } else {
            let h = menuBarHeight > 0 ? menuBarHeight : 24
            notch = CGRect(x: screen.midX - 80, y: screen.maxY - h, width: 160, height: h)
            hasNotch = false
        }
    }

    public var closed: CGRect { CGRect(x: notch.minX - Self.wing, y: notch.minY, width: notch.width + 2 * Self.wing, height: notch.height) }

    public var open: CGRect {
        let w = max(Self.openSize.width * scale, closed.width), h = notch.height + Self.openSize.height * scale
        return CGRect(x: notch.midX - w / 2, y: notch.maxY - h, width: w, height: h)
    }

    /// The window never changes its size while the island moves inside it.
    public var window: CGRect {
        CGRect(x: open.minX - Self.margin, y: open.minY - Self.margin, width: open.width + 2 * Self.margin, height: open.height + Self.margin)
    }

    /// The pointer may stray a little before the island closes. Above is the edge of the screen.
    public func holds(_ p: CGPoint) -> Bool {
        let r = open
        return p.x >= r.minX - 8 && p.x <= r.maxX + 8 && p.y >= r.minY - 8 && p.y <= r.maxY + 2
    }
}

/// Which of the players to show when more than one has a song.
public enum Chooser {
    public static func pick(_ tracks: [Track], players: Set<Player> = Set(Player.allCases)) -> Track? {
        let mine = tracks.filter { players.contains($0.player) }
        let playing = mine.filter(\.playing)
        return (playing.isEmpty ? mine : playing).max { $0.stamp < $1.stamp }
    }
}

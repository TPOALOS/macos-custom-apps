import CoreGraphics

/// Where the island goes. Coordinates are AppKit screen coordinates (origin bottom left).
public struct IslandLayout: Equatable, Sendable {
    public static let wing: CGFloat = 38
    public static let openSize = CGSize(width: 380, height: 128)        // without the notch height
    public let notch: CGRect
    public let hasNotch: Bool

    public init(screen: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?, menuBarHeight: CGFloat) {
        if safeTop > 0, let left, let right, right.minX > left.maxX {
            notch = CGRect(x: left.maxX, y: screen.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
            hasNotch = true
        } else {
            let h = menuBarHeight > 0 ? menuBarHeight : 24
            notch = CGRect(x: screen.midX - 70, y: screen.maxY - h, width: 140, height: h)
            hasNotch = false
        }
    }

    public var closed: CGRect { CGRect(x: notch.minX - Self.wing, y: notch.minY, width: notch.width + 2 * Self.wing, height: notch.height) }

    public var open: CGRect {
        let w = max(Self.openSize.width, closed.width), h = notch.height + Self.openSize.height
        return CGRect(x: notch.midX - w / 2, y: notch.maxY - h, width: w, height: h)
    }
}

/// Which of the players to show when more than one has a song.
public enum Chooser {
    public static func pick(_ tracks: [Track]) -> Track? {
        let playing = tracks.filter(\.playing)
        return (playing.isEmpty ? tracks : playing).max { $0.stamp < $1.stamp }
    }
}

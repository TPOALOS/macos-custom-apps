import CoreGraphics
import Foundation
import Testing
@testable import NotchPlayCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private func track(_ p: Player = .spotify, title: String = "A", playing: Bool = true, at: TimeInterval = 0, duration: TimeInterval = 200, position: TimeInterval? = 10) -> Track {
    Track(player: p, title: title, artist: "B", album: "C", duration: duration, playing: playing, position: position, stamp: t0.addingTimeInterval(at))
}

@Test func spotifyNotification() {
    let info: [AnyHashable: Any] = ["Player State": "Playing", "Name": " Song ", "Artist": "X", "Album": "Y", "Duration": 215_000, "Playback Position": 12.5]
    let t = Parser.track(player: .spotify, info: info, now: t0)
    #expect(t?.title == "Song" && t?.duration == 215 && t?.position == 12.5 && t?.playing == true)
}

@Test func musicNotificationHasNoPosition() {
    let t = Parser.track(player: .music, info: ["Player State": "Paused", "Name": "S", "Total Time": NSNumber(value: 60_000)], now: t0)
    #expect(t?.duration == 60 && t?.position == nil && t?.playing == false && t?.artist == "")
}

@Test func nothingToShow() {
    for info: [AnyHashable: Any] in [[:], ["Player State": "Stopped", "Name": "S"], ["Player State": "Playing"], ["Player State": "Playing", "Name": "  "], ["Player State": 3, "Name": 4]] {
        #expect(Parser.track(player: .spotify, info: info, now: t0) == nil)
    }
}

@Test func scriptOutput() {
    let s = Parser.separator
    let ok = ["paused", "Çıkış, 1", "Ünlü", "Albüm", "215000", "12500"].joined(separator: s) + "\n"
    let t = Parser.track(player: .music, scriptOutput: ok, now: t0)
    #expect(t?.title == "Çıkış, 1" && t?.duration == 215 && t?.position == 12.5 && t?.playing == false)
    for bad in ["", "stopped", "playing\(s)x", ["playing", "", "a", "b", "1", "1"].joined(separator: s), ["playing", "t", "a", "b", "1,5", "1"].joined(separator: s),
                ["playing", "t", "a", "b", "nan", "1"].joined(separator: s)] {
        #expect(Parser.track(player: .music, scriptOutput: bad, now: t0) == nil, "\(bad)")
    }
}

@Test func positionRunsOnlyWhilePlayingAndStopsAtTheEnd() {
    #expect(track().position(at: t0.addingTimeInterval(5)) == 15)
    #expect(track(playing: false).position(at: t0.addingTimeInterval(5)) == 10)
    #expect(track().position(at: t0.addingTimeInterval(1000)) == 200)
    #expect(track().position(at: t0.addingTimeInterval(-50)) == 10)
    #expect(track(position: nil).progress(at: t0) == nil)
    #expect(track(duration: 0).progress(at: t0) == nil)
    #expect(track().progress(at: t0.addingTimeInterval(90)) == 0.5)
}

@Test func playingWinsThenTheLatest() {
    #expect(Chooser.pick([]) == nil)
    #expect(Chooser.pick([track(.spotify, playing: false, at: 9), track(.music, at: 1)])?.player == .music)
    #expect(Chooser.pick([track(.spotify, at: 9), track(.music, at: 1)])?.player == .spotify)
    #expect(Chooser.pick([track(.spotify, playing: false, at: 1), track(.music, playing: false, at: 2)])?.player == .music)
}

@Test func onlySpotifyImagesAreFetched() {
    #expect(Parser.artworkURL("https://i.scdn.co/image/ab67\n") != nil)
    #expect(Parser.artworkURL("https://image-cdn-ak.spotifycdn.com/image/x") != nil)
    for bad in ["http://i.scdn.co/x", "https://evil.example/i.scdn.co", "https://i.scdn.co.evil.example/x", "https://u@i.scdn.co/x", "https://i.scdn.co:8443/x",
                "https://evilspotifycdn.com/x", "file:///etc/passwd", ""] {
        #expect(Parser.artworkURL(bad) == nil, "\(bad)")
    }
}

@Test func musicArtwork() {
    #expect(Parser.artworkData("«data tdta00FFa1»\n") == Data([0, 255, 0xA1]))
    for bad in ["", "«data tdta»", "«data tdta0»", "«data tdtaZZ»", "missing value"] { #expect(Parser.artworkData(bad) == nil) }
    #expect(Parser.artworkData("«data tdta00FF00»", limit: 2) == nil)
}

@Test func clockText() {
    #expect(Parser.clock(0) == "0:00" && Parser.clock(65.9) == "1:05" && Parser.clock(3725) == "1:02:05")
    #expect(Parser.clock(-1) == "0:00" && Parser.clock(.nan) == "0:00" && Parser.clock(.infinity) == "0:00")
}

@Test func layoutAroundTheNotch() {
    let screen = CGRect(x: 0, y: 0, width: 1280, height: 828)
    let l = IslandLayout(screen: screen, safeTop: 25, left: CGRect(x: 0, y: 803, width: 571, height: 25), right: CGRect(x: 709, y: 803, width: 571, height: 25), menuBarHeight: 25)
    #expect(l.hasNotch && l.notch == CGRect(x: 571, y: 803, width: 138, height: 25))
    #expect(l.closed.midX == 640 && l.closed.maxY == 828 && l.closed.width == 138 + 2 * IslandLayout.wing)
    #expect(l.open.midX == 640 && l.open.maxY == 828 && screen.contains(l.open))
}

@Test func layoutWithoutANotchAndOnASecondScreen() {
    let screen = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
    let l = IslandLayout(screen: screen, safeTop: 0, left: nil, right: nil, menuBarHeight: 0)
    #expect(!l.hasNotch && l.notch.height == 24 && l.notch.midX == screen.midX && l.open.maxY == screen.maxY)
}

@Test func scriptsContainNoForeignText() {
    for p in Player.allCases {
        #expect(Scripts.state(p).hasPrefix("if application \"\(p.name)\" is not running"))
        #expect(Scripts.state(p).contains("tell application \"\(p.name)\""))
        for c in Scripts.Command.allCases { #expect(Scripts.command(c, p) == "if application \"\(p.name)\" is running then tell application \"\(p.name)\" to \(c.rawValue)") }
    }
}

@Test func toggling() {
    let t = track().toggled(at: t0.addingTimeInterval(5))
    #expect(!t.playing && t.position == 15 && t.position(at: t0.addingTimeInterval(50)) == 15)
    #expect(t.toggled(at: t0.addingTimeInterval(50)).position(at: t0.addingTimeInterval(51)) == 16)
}

@Test func onlyChosenPlayers() {
    let both = [track(.spotify, at: 9), track(.music, playing: false, at: 1)]
    #expect(Chooser.pick(both, players: [.music])?.player == .music && Chooser.pick(both, players: []) == nil)
}

@Test func sizesAndWindow() {
    let screen = CGRect(x: 0, y: 0, width: 1280, height: 828)
    for size in IslandSize.allCases {
        let l = IslandLayout(screen: screen, safeTop: 0, left: nil, right: nil, menuBarHeight: 24, size: size)
        #expect(l.window.contains(l.open) && l.window.midX == l.open.midX && l.window.maxY == screen.maxY && l.open.contains(l.closed))
        #expect(l.holds(CGPoint(x: l.open.midX, y: screen.maxY)) && !l.holds(CGPoint(x: l.open.midX, y: l.open.minY - 20)))
    }
}

@Test func accentIsVividAndBright() {
    #expect(Accent.pick([]) == nil && Accent.pick(Array(repeating: .init(0.5, 0.5, 0.5), count: 9)) == nil && Accent.pick([.init(0, 0, 0)]) == nil)
    let c = Accent.pick([.init(0.1, 0.1, 0.1), .init(0, 0, 0.4), .init(0.9, 0.9, 0.9)])!
    #expect(c.b > 0.9 && c.b > c.r && c.r >= 0.25)
}

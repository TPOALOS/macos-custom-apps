import Foundation
import Testing
@testable import ComboCore

/// Settings that are never written to disk.
private final class Memory: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey k: String) -> Any? { values[k] }
    override func bool(forKey k: String) -> Bool { values[k] as? Bool ?? false }
    override func set(_ v: Bool, forKey k: String) { values[k] = v }
}

private func fresh(_ use: (Choice) -> Void) { use(Choice(Memory())) }

@Test func everythingIsOnUntilTurnedOff() {
    fresh { c in
        #expect(c.isOn("a") && c.isOn("b"))
        c.set(false, "a")
        #expect(!c.isOn("a") && c.isOn("b"))
        c.set(true, "a")
        #expect(c.isOn("a"))
    }
}

@Test func firstStartOnlyOnce() {
    fresh { c in
        let first = c.isFirstStart(), second = c.isFirstStart()
        #expect(first && !second)
    }
}

@Test func sevenCellsInTheSquare() {
    let all = Comb.centres(distance: 0.3)
    #expect(all.count == 7 && all.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
}

private let area = CGRect(x: 0, y: 25, width: 1440, height: 875)

@Test func halvesMeetWithoutAGap() {
    let l = Snap.left.frame(in: area, window: .zero)!, r = Snap.right.frame(in: area, window: .zero)!
    #expect(l.maxX == r.minX && l.minX == area.minX && r.maxX == area.maxX && l.height == area.height)
    let t = Snap.top.frame(in: area, window: .zero)!, b = Snap.bottom.frame(in: area, window: .zero)!
    #expect(abs(t.maxY - b.minY) <= 1 && b.maxY == area.maxY)
}

@Test func gapsAreTheSameEverywhere() {
    let l = Snap.left.frame(in: area, window: .zero, gap: 10)!, r = Snap.right.frame(in: area, window: .zero, gap: 10)!
    #expect(l.minX == 10 && l.minY == 35 && r.minX - l.maxX == 10 && r.maxX == 1430)
}

@Test func againTakesAThirdAndTwoThirds() {
    let w = (0..<4).map { Snap.left.frame(in: area, window: .zero, turn: $0)!.width }
    #expect(w == [720, 480, 960, 720])
    #expect(Snap.topLeft.frame(in: area, window: .zero, turn: 1) == Snap.topLeft.frame(in: area, window: .zero))
}

@Test func everyPlaceIsOnTheScreen() {
    for s in Snap.allCases {
        for g in [0.0, 8, 5000] {
            if let f = s.frame(in: area, window: CGRect(x: 5, y: 5, width: 3000, height: 300), gap: g) { #expect(area.contains(f) && f.width > 0 && f.height > 0, "\(s) \(g)") }
        }
    }
    #expect(Snap.screen.frame(in: area, window: .zero) == nil && Snap.restore.frame(in: area, window: .zero) == nil)
}

@Test func screens() {
    let a = CGRect(x: 0, y: 25, width: 1000, height: 775), b = CGRect(x: 1000, y: 0, width: 2000, height: 1000)
    #expect(Screens.flip(CGRect(x: 0, y: 0, width: 1000, height: 775), mainHeight: 800) == a)
    #expect(Screens.index(of: CGRect(x: 900, y: 100, width: 300, height: 100), in: [a, b]) == 1)
    #expect(Screens.index(of: CGRect(x: -900, y: 100, width: 30, height: 10), in: [a, b]) == 0 && Screens.index(of: a, in: []) == nil)
    #expect(Screens.move(a, from: a, to: b) == CGRect(x: 1000, y: 0, width: 1000, height: 775))
    #expect(a.contains(Screens.move(b, from: b, to: a)))
}

private let t0 = Date(timeIntervalSince1970: 1_000_000)

@Test func breakComesAndGoes() {
    var b = Breaks(work: 120, rest: 20, now: t0), events: [Int: Breaks.Event] = [:]
    for s in 1...200 {
        let e = b.tick(now: t0.addingTimeInterval(Double(s)), idle: 0)
        if e != .none { events[s] = e }
    }
    #expect(events == [120: .begin, 140: .end])
}

@Test func beingAwayIsABreak() {
    var b = Breaks(work: 120, rest: 20, now: t0)
    _ = b.tick(now: t0.addingTimeInterval(50), idle: 0)
    _ = b.tick(now: t0.addingTimeInterval(100), idle: 70)
    #expect(b.left(now: t0.addingTimeInterval(100)) == 120)
    #expect(b.tick(now: t0.addingTimeInterval(900), idle: 0) == .none && b.left(now: t0.addingTimeInterval(900)) == 120)      // asleep meanwhile
}

@Test func skipAndPause() {
    var b = Breaks(work: 1, rest: 0, now: t0)
    #expect(b.work == 60 && b.rest == 5)
    b.startBreak(now: t0)
    #expect(b.left(now: t0) == 5)
    b.skip(now: t0)
    #expect(b.left(now: t0) == 60)
    b.togglePause(now: t0)
    #expect(b.left(now: t0) == nil && b.tick(now: t0.addingTimeInterval(50), idle: 0) == .none)
    b.togglePause(now: t0)
    #expect(b.left(now: t0) == 60 && Breaks.text(20) == "20 s" && Breaks.text(91) == "2 min" && Breaks.text(1200) == "20 min")
}

@Test func notes() {
    #expect(Jot.kept("a") == "a" && Jot.kept(String(repeating: "x", count: Jot.limit + 1)).count == Jot.limit / 2)
    #expect(Jot.count("") == "0 words" && Jot.count(" bir ") == "1 word" && Jot.count("bir\niki üç") == "3 words")
}

@Test func someStartTurnedOff() {
    fresh { c in
        #expect(!c.isOn("a", standard: false))
        c.set(true, "a")
        #expect(c.isOn("a", standard: false))
    }
}

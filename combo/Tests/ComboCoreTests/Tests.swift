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

// MARK: MathPad

private func calc(_ s: String, degrees: Bool = true) throws -> Double {
    var c = Calc(degrees: degrees)
    return try c.run(s).value
}

private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-12 * max(1, abs(b)) }

@Test func arithmetic() throws {
    #expect(try calc("1 + 2 * 3") == 7 && calc("(1 + 2) * 3") == 9 && calc("2^3^2") == 512 && calc("-2^2") == -4 && calc("2^-1") == 0.5)
    #expect(try calc("10 / 4") == 2.5 && calc("3,5 + 1") == 4.5 && calc("2 × 3 ÷ 4") == 1.5 && calc("5!") == 120 && calc("50%") == 0.5 && calc("--3") == 3)
}

@Test func implicitProducts() throws {
    #expect(try near(calc("2pi"), 2 * .pi) && calc("3(4 + 1)") == 15 && calc("(1+1)(2+2)") == 8 && calc("2 sqrt(9)") == 6 && calc("2e") == 2 * M_E)
}

@Test func scientificNumbers() throws {
    #expect(try calc("6.02e23") == 6.02e23 && calc("1e-9") == 1e-9 && calc("1E3 + 1") == 1001)
}

@Test func anglesAndFunctions() throws {
    #expect(try calc("sin(30)") == 0.5 || near(calc("sin(30)"), 0.5))
    #expect(try calc("sin 180") == 0 && calc("cos(90)") == 0 && calc("tan 45") == 1 || near(calc("tan 45"), 1))
    #expect(try near(calc("sin(pi/2)", degrees: false), 1) && calc("sin(pi)", degrees: false) == 0)
    #expect(try near(calc("sin(90°)", degrees: false), 1) && calc("sin(90°)") == 1)
    #expect(try near(calc("asin(0.5)"), 30) && calc("sqrt 16") == 4 && calc("√16") == 4 && calc("log 1000") == 3 && near(calc("ln e"), 1) && calc("log2 8") == 3)
    #expect(throws: CalcError.self) { try calc("tan 90") }
}

@Test func constantsAndNames() throws {
    #expect(try calc("c") == 299_792_458 && calc("qe") == 1.602_176_634e-19 && near(calc("hbar"), 1.054_571_817e-34))
    var c = Calc()
    _ = try c.run("m = 2")
    _ = try c.run("v = 3")
    #expect(try c.run("0.5 m v^2").value == 9 && c.run("ans * 2").value == 18)
    #expect(throws: CalcError.reserved("pi")) { try c.run("pi = 3") }
    #expect(throws: CalcError.reserved("g")) { try c.run("g = 10") }
}

@Test func mistakesAreNamed() {
    #expect(throws: CalcError.empty) { try calc("  ") }
    #expect(throws: CalcError.parenthesis) { try calc("(1 + 2") }
    #expect(throws: CalcError.unknown("foo")) { try calc("foo + 1") }
    #expect(throws: CalcError.unexpected(")")) { try calc("1 + 2)") }
    #expect(throws: CalcError.unexpected("$")) { try calc("2 $ 3") }
    for bad in ["1/0", "sqrt(-1)", "ln 0", "asin 2", "(-8)^(1/3)", "171!", "2.5!", "10^400"] { #expect(throws: CalcError.self, "\(bad)") { try calc(bad) } }
}

@Test func resultsAsText() {
    #expect(Calc.text(0.5) == "0.5" && Calc.text(1234.5678) == "1234.5678" && Calc.text(-2) == "-2" && Calc.text(0) == "0")
    #expect(Calc.text(6.02214076e23) == "6.02214076e23" && Calc.text(1.602176634e-19) == "1.602176634e-19" && Calc.text(1e12) == "1e12")
    #expect(Calc.text(0.1 + 0.2) == "0.3" && Calc.text(1.0 / 3, digits: 4) == "0.3333" && Calc.text(123_456_789_012) == "123456789012")
    #expect(Calc.pretty(6.02214076e23) == "6.02214076 × 10²³" && Calc.pretty(1e-9) == "1 × 10⁻⁹" && Calc.pretty(42) == "42")
}

// MARK: CardBox

@Test func cardsComeBackLater() {
    var d = Deck()
    #expect(d.add(front: " F = ? ", back: "m a", subject: "Physics", now: t0) && !d.add(front: "", back: "x", now: t0))
    let id = d.cards[0].id
    #expect(d.due(now: t0).count == 1 && d.cards[0].front == "F = ?")
    d.answer(id, knew: true, now: t0)
    #expect(d.cards[0].box == 2 && d.due(now: t0).isEmpty && d.due(now: t0.addingTimeInterval(86400)).count == 1)
    d.answer(id, knew: true, now: t0)
    d.answer(id, knew: true, now: t0)
    d.answer(id, knew: true, now: t0)
    d.answer(id, knew: true, now: t0)
    #expect(d.cards[0].box == 5 && d.cards[0].due == t0.addingTimeInterval(16 * 86400))
    d.answer(id, knew: false, now: t0)
    #expect(d.cards[0].box == 1 && d.due(now: t0).count == 1)
}

@Test func subjectsAndOrder() {
    var d = Deck()
    d.add(front: "a", back: "1", subject: "Maths", now: t0.addingTimeInterval(5))
    d.add(front: "b", back: "2", subject: "Physics", now: t0)
    d.add(front: "c", back: "3", now: t0)
    #expect(d.subjects == ["Maths", "Physics"] && d.due(now: t0.addingTimeInterval(9)).map(\.front) == ["b", "c", "a"] && d.due(now: t0.addingTimeInterval(9), subject: "Maths").map(\.front) == ["a"])
    d.remove(d.cards[0].id)
    #expect(d.cards.count == 2)
}

@Test func cardsFromLines() {
    let l = Deck.lines("sin 30\t0.5\nF | m a\n v = ? ; s / t \nno separator\n | empty\na;b;c")
    #expect(l.map(\.front) == ["sin 30", "F", "v = ?"] && l.map(\.back) == ["0.5", "m a", "s / t"])
}

// MARK: StudyPal

@Test func roundsOfFocus() {
    var f = Focus(focus: 25, short: 5, long: 15, longAfter: 2, now: t0)
    f.start(now: t0)
    #expect(f.left(now: t0.addingTimeInterval(60)) == 1440 && f.tick(now: t0.addingTimeInterval(60), continuing: false) == nil)
    #expect(f.tick(now: t0.addingTimeInterval(1500), continuing: false) == .focus && f.state == .waiting(.short) && f.done == 1)
    f.start(.short, now: t0)
    #expect(f.skip(now: t0) == .short && f.state == .waiting(.focus))
    f.start(now: t0)
    #expect(f.following == .long && f.tick(now: t0.addingTimeInterval(1500), continuing: true) == .focus && f.done == 2)
    if case .running(let k, _) = f.state { #expect(k == .long) } else { Issue.record("the long break should run") }
}

@Test func pauseKeepsTheTime() {
    var f = Focus(now: t0)
    f.start(now: t0)
    f.pause(now: t0.addingTimeInterval(100))
    #expect(f.left(now: t0.addingTimeInterval(9999)) == 1400 && f.tick(now: t0.addingTimeInterval(9999), continuing: false) == nil)
    f.resume(now: t0.addingTimeInterval(10_000))
    #expect(f.left(now: t0.addingTimeInterval(10_000)) == 1400 && abs(f.progress(now: t0.addingTimeInterval(10_000)) - 100.0 / 1500) < 1e-9)
    f.stop()
    #expect(f.state == .idle && f.left(now: t0) == nil && Focus.clock(1500) == "25:00" && Focus.clock(59.2) == "1:00")
}

@Test func aNewDayCountsFromZero() {
    var f = Focus(now: t0)
    f.restore(done: 3, day: Focus.day(t0), now: t0)
    #expect(f.done == 3)
    _ = f.tick(now: t0.addingTimeInterval(2 * 86400), continuing: false)
    #expect(f.done == 0)
    f.restore(done: 7, day: "1999-1-1", now: t0)
    #expect(f.done == 0)
}

@Test func aWeekOfRounds() {
    var f = Focus(focus: 25, now: t0)
    f.start(now: t0)
    _ = f.tick(now: t0.addingTimeInterval(1500), continuing: false)
    let w = f.week(now: t0.addingTimeInterval(1500))
    #expect(w.count == 7 && w.last?.rounds == 1 && w.dropLast().allSatisfy { $0.rounds == 0 })
    var g = Focus(now: t0)
    g.restore(done: 0, day: "", now: t0, history: [Focus.day(t0.addingTimeInterval(-86400)): 3, "x": 0])
    #expect(g.week(now: t0)[5].rounds == 3 && g.history.count == 1)
}

@Test func editingAndCopyingCards() {
    var d = Deck()
    d.add(front: "F", back: "m a", subject: "Physics", now: t0)
    let id = d.cards[0].id
    d.answer(id, knew: true, now: t0)
    #expect(d.update(id, front: " Newton 2 ", back: "F = m a", subject: "Physics") && d.cards[0].front == "Newton 2" && d.cards[0].box == 2)
    #expect(!d.update(id, front: "", back: "x", subject: "") && !d.update(UUID(), front: "a", back: "b", subject: ""))
    d.add(front: "two\nlines", back: "b", now: t0)
    let text = d.text()
    #expect(text == "Newton 2 | F = m a\ntwo lines | b" && Deck.lines(text).count == 2 && d.text(subject: "Physics") == "Newton 2 | F = m a")
}

// MARK: Looks

@Test func everyLookIsReadable() {
    #expect(Set(Look.all.map(\.id)).count == Look.all.count)
    for l in Look.all {
        #expect(l.text.contrast(l.background) >= 7, "\(l.id) text")
        let a = l.ansi
        #expect(a.count == 16, "\(l.id)")
        for i in 1...6 { #expect(a[i].contrast(l.background) >= 3.5, "\(l.id) colour \(i)") }
        for i in 9...14 { #expect(a[i].contrast(l.background) >= 4.5, "\(l.id) bright colour \(i)") }
        #expect(a[8].contrast(l.background) >= 3, "\(l.id) grey")
        #expect((-1...6).contains(l.systemAccent))
        // on the wallpaper and on the cards, both colours carry text: the month, the date
        for sky in l.sky {
            #expect(l.accent.contrast(sky) >= 3, "\(l.id) accent on \(sky.hex): \(l.accent.contrast(sky))")
            #expect(l.accent2.contrast(sky) >= 3, "\(l.id) second colour on \(sky.hex): \(l.accent2.contrast(sky))")
        }
        #expect((0...3).contains(l.weight))
    }
    #expect(Look.all.count >= 15 && Look.all.filter(\.dark).count >= 8 && Look.all.filter { !$0.dark }.count >= 5)
}

@Test func coloursAreRight() {
    #expect(RGB(hex: 0x7AA2F7).hex == "#7AA2F7")
    #expect(abs(RGB.white.contrast(.black) - 21) < 1e-9)
    let red = RGB(h: 0, s: 1, l: 0.5)
    #expect(red.hex == "#FF0000")
    let back = RGB(hex: 0x3A6EA5).hsl
    #expect(RGB(h: back.h, s: back.s, l: back.l).hex == "#3A6EA5")
}

@Test func theSameWallpaperEveryTime() {
    var a = Seeded("midnight-orbs"), b = Seeded("midnight-orbs"), c = Seeded("ocean-orbs")
    let x = (0..<5).map { _ in a.next() }, y = (0..<5).map { _ in b.next() }, z = (0..<5).map { _ in c.next() }
    #expect(x == y && x != z)
}

@Test func theFirstStateIsKept() throws {
    var first = Before()
    first.dark = false
    first.accent = .init(nil)
    var later = Before()
    later.dark = true
    later.accent = .init(4)
    later.terminal = ["Basic", "Basic"]
    let m = first.merged(with: later)
    #expect(m.dark == false && m.accent == .init(nil) && m.terminal == ["Basic", "Basic"])
    let again = try JSONDecoder().decode(Before.self, from: JSONEncoder().encode(m))
    #expect(again == m)
}

@Test func widgetsStayInProportionAndOnScreen() {
    for screen in [CGRect(x: 0, y: 0, width: 1440, height: 875), CGRect(x: 0, y: 0, width: 1512, height: 944), CGRect(x: 0, y: 0, width: 2560, height: 1410), CGRect(x: 1920, y: 40, width: 1280, height: 760)] {
        for size in [0.85, 1, 1.2] {
            let u = WidgetLayout.unit(screen, size: size)
            for spot in Spot.allCases {
                for kinds in [WidgetLayout.order, ["clock", "calendar"], ["battery"], ["clock", "battery", "system"], ["calendar", "system"],
                              ["clock", "calendar", "battery", "system"], ["note", "countdown", "progress"], ["world", "battery", "system", "countdown", "progress"]] {
                    let f = WidgetLayout.frames(kinds, in: screen, spot: spot, unit: u)
                    #expect(Set(f.keys) == Set(kinds))
                    for (k, r) in f {
                        #expect(screen.contains(r), "\(k) \(spot) leaves \(screen): \(r)")
                        // every side is a whole number of units and gaps
                        #expect(r.size == WidgetLayout.size(k, u))
                    }
                    let list = Array(f.values)
                    for i in list.indices { for j in list.indices where i < j { #expect(!list[i].insetBy(dx: 1, dy: 1).intersects(list[j]), "\(spot) \(kinds) overlap") } }
                    if spot != .left { #expect(f.values.allSatisfy { $0.maxX < screen.maxX - u }, "the right side is for the icons") }
                }
            }
        }
    }
    #expect(WidgetLayout.size("calendar", 100) == CGSize(width: 210, height: 210))
    #expect(WidgetLayout.size("clock", 100).width == WidgetLayout.size("calendar", 100).width)
}

@Test func foldersAddUp() {
    var a = Before(); a.folders = ["/x"]
    var b = Before(); b.folders = ["/y", "/x"]
    #expect(a.merged(with: b).folders == ["/x", "/y"])
    #expect(Before().merged(with: Before()).folders == nil)
}

@Test func terminalColoursAndPrompt() {
    #expect(RGB(hex: 0x000000).xterm256 == 16)
    #expect(RGB(hex: 0xFFFFFF).xterm256 == 231)
    #expect(RGB(hex: 0xFF0000).xterm256 == 196)
    #expect(RGB(hex: 0x808080).xterm256 == 244)
    for l in Look.all {
        let p = l.zshPrompt
        #expect(p.contains("PROMPT=") && p.contains("vcs_info"))
        // the colour the terminal shows stays close to the look
        let i = l.accent.xterm256
        #expect((16...255).contains(i))
    }
}

@Test func timetable() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let monday9 = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9, minute: 10))!     // a Monday
    var t = Timetable()
    let ok1 = t.add(Lesson("Physics", weekday: 2, start: 9 * 60, end: 9 * 60 + 40))
    #expect(ok1)
    let ok2 = t.add(Lesson("Maths", weekday: 2, start: 10 * 60, end: 10 * 60 + 40))
    #expect(ok2)
    let ok3 = t.add(Lesson("Chemistry", weekday: 4, start: 8 * 60 + 30, end: 9 * 60 + 10))
    #expect(ok3)
    let ok4 = t.add(Lesson("  ", weekday: 2, start: 0, end: 10))
    #expect(!ok4)
    let ok5 = t.add(Lesson("Backwards", weekday: 2, start: 600, end: 500))
    #expect(!ok5)
    #expect(t.now(monday9, cal)?.name == "Physics")
    #expect(t.next(monday9, cal)?.lesson.name == "Maths")
    #expect(cal.component(.hour, from: t.next(monday9, cal)!.at) == 10)
    let evening = cal.date(byAdding: .hour, value: 10, to: monday9)!
    #expect(t.now(evening, cal) == nil)
    #expect(t.next(evening, cal)?.lesson.name == "Chemistry")
    #expect(cal.component(.weekday, from: t.next(evening, cal)!.at) == 4)
    // a week later the first lesson comes round again
    var one = Timetable([Lesson("Art", weekday: 2, start: 8 * 60, end: 9 * 60)])
    #expect(one.next(monday9, cal)?.lesson.name == "Art")
    #expect(cal.dateComponents([.day], from: monday9, to: one.next(monday9, cal)!.at).day == 6)
    one.remove(one.lessons[0].id)
    #expect(one.next(monday9, cal) == nil)
    #expect(t.subjects == ["Physics", "Maths", "Chemistry"])
    let read = Timetable.lines("Mon 9:00-9:40 Physics\nPazartesi 10.00 - 10.40 Matematik\nÇarşamba 08:30–09:10 Kimya\nnonsense\nFri 10:00-09:00 Wrong")
    #expect(read.map(\.name) == ["Physics", "Matematik", "Kimya"])
    #expect(read.map(\.weekday) == [2, 2, 4])
    #expect(read[2].start == 8 * 60 + 30 && read[2].end == 9 * 60 + 10)
}

@Test func studyStatsAndSubjects() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func key(_ back: Int) -> String { Focus.day(Calendar.current.date(byAdding: .day, value: -back, to: now)!) }
    let h = [key(0): 2, key(1): 3, key(2): 1, key(5): 4, key(6): 1, key(7): 1, key(20): 2]
    let s = StudyStats(history: h, log: [key(0): ["Physics": 2], key(1): ["Maths": 1, "Physics": 1], key(9): ["Chemistry": 5]], now: now)
    #expect(s.streak == 3 && s.today == 2 && s.week == 11)
    #expect(s.best == 3)
    #expect(s.month.count == 28 && s.month.last == 2 && s.month.reduce(0, +) == 14)
    #expect(s.subjects.map(\.name) == ["Physics", "Maths"] && s.subjects.map(\.rounds) == [3, 1])
    // no round yet today: the streak still counts until yesterday
    let y = StudyStats(history: [key(1): 1, key(2): 1], log: [:], now: now)
    #expect(y.streak == 2 && y.today == 0)
    #expect(StudyStats(history: [:], log: [:], now: now).streak == 0)
    // a finished round goes to its subject
    var f = Focus(focus: 1, now: now)
    f.subject = "Physics"
    f.start(now: now)
    _ = f.tick(now: now.addingTimeInterval(61), continuing: false)
    #expect(f.log[Focus.day(now)]?["Physics"] == 1)
}

@Test func readyDecks() {
    var fronts = Set<String>()
    for d in ReadyDeck.all {
        #expect(d.cards.count >= 8, "\(d.id)")
        for c in d.cards {
            #expect(!c.front.isEmpty && !c.back.isEmpty)
            #expect(fronts.insert(d.subject + c.front).inserted, "\(c.front) twice")
        }
    }
    var deck = Deck()
    let now = Date()
    let n = deck.add(ReadyDeck.all[0], now: now)
    #expect(n == ReadyDeck.all[0].cards.count)
    let again = deck.add(ReadyDeck.all[0], now: now)
    #expect(again == 0)          // not twice
    #expect(deck.subjects == ["Physics"])
}

@Test func lessonsDoNotOverlap() {
    var t = Timetable([Lesson("Physics", weekday: 2, start: 540, end: 580), Lesson("Maths", weekday: 2, start: 600, end: 640)])
    let clash = t.add(Lesson("Art", weekday: 2, start: 570, end: 610))
    #expect(!clash)
    let touching = t.add(Lesson("Break", weekday: 2, start: 580, end: 600))
    #expect(touching)
    #expect(t.room(2, from: 640) == 24 * 60 - 640)
    #expect(t.room(2, from: 500) == 40)
    let id = t.lessons.first { $0.name == "Physics" }!.id
    let longer = t.update(id, name: "Physics", start: 540, end: 590)
    #expect(!longer)                                       // would run into the break
    let renamed = t.update(id, name: "  Fizik ", start: 530, end: 580)
    #expect(renamed)
    #expect(t.day(2).map(\.name) == ["Fizik", "Break", "Maths"])
    let copied = t.copy(day: 2, to: 3)
    #expect(copied == 3 && t.day(3).count == 3)
    let again = t.copy(day: 2, to: 3)
    #expect(again == 0)
    t.clear(day: 2)
    #expect(t.day(2).isEmpty && t.day(3).count == 3)
}

@Test func findingCommands() {
    let items = [("Start Focus", "StudyPal"), ("Midnight", "Looks"), ("Learn", "CardBox"), ("Keep Awake for 1 Hour", "StayUp"), ("Open MathPad Settings", "MathPad"), ("Çalışma", "StudyPal")]
    #expect(Finder.rank("focus", items).first == 0)
    #expect(Finder.rank("mid", items) == [1])
    #expect(Finder.rank("cards", items).isEmpty)
    #expect(Finder.rank("cardbox", items) == [2])
    #expect(Finder.rank("awake hour", items) == [3])
    #expect(Finder.rank("calisma", items) == [5])                     // without the Turkish letters
    #expect(Finder.rank("", items).count == items.count)
    #expect(Set(Finder.rank("study", items)) == [0, 5])                 // by the name of the app
}

@Test func versions() throws {
    #expect(Version("0.12.1")! < Version("0.13")!)
    #expect(Version("0.9.0")! < Version("0.10.0")!)
    #expect(Version("combo-v1.0")! == Version("1.0.0")!)
    #expect(Version("1.x") == nil && Version("") == nil)
    let json = """
    [{"tag_name": "combo-v0.14.0", "draft": false, "prerelease": true, "html_url": "https://github.com/a/b/releases/tag/combo-v0.14.0"},
     {"tag_name": "combo-v0.13.0", "draft": false, "prerelease": false, "html_url": "https://github.com/a/b/releases/tag/combo-v0.13.0"},
     {"tag_name": "notchplay-v9.0", "draft": false, "prerelease": false, "html_url": "https://github.com/a/b/releases/tag/notchplay-v9.0"},
     {"tag_name": "combo-v0.12.1", "draft": false, "prerelease": false, "html_url": "https://github.com/a/b/releases/tag/combo-v0.12.1"}]
    """.data(using: .utf8)!
    let n = try #require(Version.newer(in: json, than: Version("0.12.1")!))
    #expect(n.version == Version("0.13.0")! && n.page.hasSuffix("combo-v0.13.0"))
    #expect(Version.newer(in: json, than: Version("0.13.0")!) == nil)
    #expect(Version.newer(in: Data("nonsense".utf8), than: Version("0.1")!) == nil)
}

@Test func backups() throws {
    let data = try Backup.make(apps: ["timetable": ["lessons": Data([1, 2, 3]), "length": 45], "evil": ["x": 1]],
                               app: ["on.studypal": true, "theme.look": "dark", "NSWindow Frame x": "1 2 3 4", "desk.look": "ink"], version: "0.13.0", now: Date())
    let back = try Backup.read(data, known: ["timetable", "studypal"])
    #expect(back.apps.keys.sorted() == ["timetable"])
    #expect(back.apps["timetable"]?["lessons"] as? Data == Data([1, 2, 3]))
    #expect(back.apps["timetable"]?["length"] as? Int == 45)
    #expect(back.app.keys.sorted() == ["desk.look", "on.studypal", "theme.look"])
    #expect(back.version == "0.13.0")
    #expect(throws: Backup.Problem.notABackup) { try Backup.read(Data("<plist><dict/></plist>".utf8), known: []) }
}

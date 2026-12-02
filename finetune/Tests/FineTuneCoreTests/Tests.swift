import Foundation
import Testing
@testable import FineTuneCore

private final class Fake: Preferences {
    struct Place: Hashable { let domain: Domain, key: String }
    var values: [Place: Value] = [:]
    var refuses = false
    func read(_ d: Domain, _ k: String) -> Value? { values[Place(domain: d, key: k)] }
    func write(_ d: Domain, _ k: String, _ v: Value?) -> Bool {
        if refuses { return false }
        values[Place(domain: d, key: k)] = v
        return true
    }
}

private let hide = Tweaks.find("dock.autohide"), recent = Tweaks.find("dock.recent"), delay = Tweaks.find("dock.delay"), kind = Tweaks.find("shot.type")

@Test func everyTweakIsItsOwn() {
    #expect(Set(Tweaks.all.map(\.id)).count == Tweaks.all.count)
    #expect(Set(Tweaks.all.map { Fake.Place(domain: $0.domain, key: $0.key) }).count == Tweaks.all.count)
    for t in Tweaks.all { if case .choice(let o) = t.kind { #expect(o.first?.value == nil && Set(o).count == o.count) } }
}

@Test func standardsWhenNothingIsSet() {
    let t = Tuner(Fake(), saved: nil) { _ in }
    #expect(!t.isOn(hide) && t.isOn(recent) && t.option(delay)?.value == nil && t.option(delay) != nil && t.changed == 0)
}

@Test func valuesInOtherForms() {
    let f = Fake()
    f.values[.init(domain: hide.domain, key: hide.key)] = .int(1)
    f.values[.init(domain: delay.domain, key: delay.key)] = .int(0)
    f.values[.init(domain: kind.domain, key: kind.key)] = .string("tiff")
    let t = Tuner(f, saved: nil) { _ in }
    #expect(t.isOn(hide) && t.option(delay)?.title == "None" && t.option(kind) == nil)
}

@Test func backToHowItWas() {
    let f = Fake()
    f.values[.init(domain: delay.domain, key: delay.key)] = .double(0.33)          // the user's own, not offered
    let t = Tuner(f, saved: nil) { _ in }
    t.set(hide, on: true)
    t.set(delay, Option("None", .double(0)))
    t.set(delay, Option("Long", .double(0.8)))
    #expect(t.changed == 2 && t.waiting.contains(.dock))
    t.undo()
    #expect(t.changed == 0 && f.read(hide.domain, hide.key) == nil && f.read(delay.domain, delay.key) == .double(0.33))
}

@Test func turningBackIsNoChange() {
    let t = Tuner(Fake(), saved: nil) { _ in }
    t.set(hide, on: true)
    t.set(hide, on: false)
    #expect(t.changed == 0)
}

@Test func rememberedAcrossStarts() {
    let f = Fake()
    var saved: Data?
    Tuner(f, saved: nil) { saved = $0 }.set(recent, on: false)
    let again = Tuner(f, saved: saved) { saved = $0 }
    #expect(again.changed == 1 && !again.isOn(recent))
    again.undo()
    #expect(f.read(recent.domain, recent.key) == nil && Tuner(f, saved: saved) { _ in }.changed == 0)
    #expect(Tuner(f, saved: Data("x".utf8)) { _ in }.changed == 0)
}

@Test func refusedChangesAreNotRemembered() {
    let f = Fake()
    f.refuses = true
    let t = Tuner(f, saved: nil) { _ in }
    #expect(!t.set(hide, on: true) && t.changed == 0 && t.waiting.isEmpty)
}

@Test func aFailedUndoIsKept() {
    let f = Fake()
    let t = Tuner(f, saved: nil) { _ in }
    t.set(hide, on: true)
    f.refuses = true
    t.undo()
    #expect(t.changed == 1)
}

@Test func nothingThatProtectsTheMac() {
    let allowed: Set<Domain> = [.app("com.apple.dock"), .app("com.apple.finder"), .app("com.apple.screencapture"), .app("com.apple.desktopservices"), .global, .thisMac]
    #expect(Tweaks.all.allSatisfy { allowed.contains($0.domain) })
}

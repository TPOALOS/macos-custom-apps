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

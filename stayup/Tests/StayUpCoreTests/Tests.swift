import Foundation
import Testing
@testable import StayUpCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)

@Test func timedSessionEnds() {
    let s = Session(start: t0, minutes: 30)
    #expect(!s.isOver(at: t0.addingTimeInterval(1799)) && s.isOver(at: t0.addingTimeInterval(1800)))
    #expect(Session(start: t0, minutes: 0).isOver(at: t0.addingTimeInterval(60)))
}

@Test func openEndedSessionDoesNot() {
    let s = Session(start: t0, minutes: nil)
    #expect(!s.isOver(at: .distantFuture) && s.remaining(at: t0) == nil)
}

@Test func remainingText() {
    #expect(Session(start: t0, minutes: 30).remaining(at: t0.addingTimeInterval(61)) == "29 min")
    #expect(Session(start: t0, minutes: 120).remaining(at: t0) == "2 h 0 min")
    #expect(Session(start: t0, minutes: 1).remaining(at: t0.addingTimeInterval(900)) == "0 min")
}

@Test func lowBattery() {
    #expect(Rules.mustStop(Power(onBattery: true, percent: 19)))
    #expect(!Rules.mustStop(Power(onBattery: true, percent: 20)))
    #expect(!Rules.mustStop(Power(onBattery: false, percent: 5)))
    #expect(!Rules.mustStop(Power(onBattery: true, percent: nil)))
}

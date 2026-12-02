import Foundation
import Testing
@testable import NetMeterCore

@Test func onlyRealInterfaces() {
    for n in ["en0", "en12"] { #expect(Traffic.counts(n)) }
    for n in ["lo0", "utun3", "awdl0", "bridge0", "en", "enx"] { #expect(!Traffic.counts(n)) }
}

@Test func differences() {
    let a = ["en0": Counter(down: 100, up: 10)]
    #expect(Traffic.between(a, ["en0": Counter(down: 350, up: 10)]) == Counter(down: 250, up: 0))
    #expect(Traffic.between(a, ["en0": Counter(down: 350, up: 10), "en5": Counter(down: 9_000_000, up: 1)]) == Counter(down: 250, up: 0))
    #expect(Traffic.between(a, [:]) == Counter(down: 0, up: 0))
}

@Test func wrapAndReset() {
    let top = UInt64(UInt32.max)
    #expect(Traffic.step(top - 99, 400) == 500)
    #expect(Traffic.step(5000, 100) == 0)
    #expect(Traffic.step(top * 4, 100) == 0)
}

@Test func texts() {
    #expect(Traffic.text(0) == "0 KB" && Traffic.text(499) == "0 KB" && Traffic.text(12_300) == "12 KB")
    #expect(Traffic.text(999_400) == "999 KB" && Traffic.text(999_600) == "1.0 MB" && Traffic.text(1_250_000) == "1.2 MB")
    #expect(Traffic.text(99_960_000) == "100 MB" && Traffic.text(3_400_000_000) == "3.4 GB" && Traffic.text(-5) == "0 KB")
}

@Test func rates() {
    #expect(Traffic.rate(3000, over: 1.5) == 2000 && Traffic.rate(3000, over: 0) == 0)
}

@Test func bits() {
    #expect(Traffic.text(125_000, bits: true) == "1.0 Mb" && Traffic.text(1000, bits: true) == "8 Kb")
    for b in [false, true] {
        let most = Traffic.widest(bits: b).map(\.count).max()!
        for e in 0..<11 { for d in [1.0, 4.4, 9.9, 9.99] { #expect(Traffic.text(d * pow(10, Double(e)), bits: b).count <= most) } }
    }
}

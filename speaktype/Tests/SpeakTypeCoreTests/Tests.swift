import Testing
@testable import SpeakTypeCore

@Test func shortcutInEveryPhase() {
    #expect([Phase.idle, .preparing, .listening, .finishing].map(Press.next) == [.start, .cancel, .stop, .ignore])
}

@Test func ownLanguagesFirstAndOnlyThoseOnTheMac() {
    let on = ["en_US", "tr_TR", "pt-BR"]
    #expect(Language.offer(preferred: ["tr-TR", "en-TR", "ja-JP", "tr-TR"], onDevice: on) == ["tr-TR", "en-US", "pt-BR"])
    #expect(Language.offer(preferred: ["ja"], onDevice: []) == [])
    #expect(Language.offer(preferred: [], onDevice: on) == ["en-US", "pt-BR", "tr-TR"])
}

@Test func joining() {
    #expect(Text.join("", " merhaba ") == "merhaba" && Text.join("bir", "iki") == "bir iki" && Text.join("bir ", "") == "bir" && Text.join(" ", "\n") == "")
}

@Test func tailOfLongTexts() {
    #expect(Text.tail("kısa") == "kısa")
    let t = Text.tail(String(repeating: "ş", count: 500))
    #expect(t.count == 120 && t.hasPrefix("\u{2026}"))
}

@Test func transcriptFollowsCorrections() {
    var t = Transcript()
    for s in ["bugün", "bugün hava", "bu gün hava çok güzel", "", "Bugün hava çok güzel."] { t.hear(s) }
    #expect(t.text == "Bugün hava çok güzel.")
}

@Test func transcriptSurvivesARestartAfterAPause() {
    var t = Transcript()
    for s in ["bir iki üç dört beş", "sonra", "sonra altı", "sonra altı yedi"] { t.hear(s) }
    #expect(t.text == "bir iki üç dört beş sonra altı yedi")
}

@Test func lettingGo() {
    #expect([Phase.idle, .preparing, .listening, .finishing].map(Press.released) == [.ignore, .cancel, .stop, .ignore])
}

@Test func output() {
    #expect(Text.output("Merhaba dünya", space: true, lowercase: true) == "merhaba dünya ")
    #expect(Text.output("NASA haber", space: false, lowercase: true) == "NASA haber")
    #expect(Text.output("", space: true, lowercase: true) == "" && Text.output("A", space: false, lowercase: false) == "A")
}

@Test func loudness() {
    #expect(Loudness.level(meanSquare: 0) == 0 && Loudness.level(meanSquare: .nan) == 0 && Loudness.level(meanSquare: 1) == 1)
    #expect(Loudness.level(meanSquare: 0.0001) < Loudness.level(meanSquare: 0.001))
    #expect(Limits.seconds(0) == 60 && Limits.seconds(5) == 300 && Limits.seconds(99) == 600)
}

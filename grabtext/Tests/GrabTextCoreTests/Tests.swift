import CoreGraphics
import Testing
@testable import GrabTextCore

private func p(_ t: String, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat = 0.05) -> Piece { Piece(t, CGRect(x: x, y: y, width: 0.2, height: h)) }

@Test func topToBottomAndLeftToRight() {
    #expect(Lines.text([p("c", 0.1, 0.2), p("b", 0.6, 0.805), p("a", 0.1, 0.8)], keepBreaks: true) == "a b\nc")
}

@Test func closeLinesStayApart() {
    #expect(Lines.text([p("one", 0, 0.50), p("two", 0, 0.46)], keepBreaks: true) == "one\ntwo")
}

@Test func paragraph() {
    #expect(Lines.text([p("one", 0, 0.5), p("two", 0, 0.4)], keepBreaks: false) == "one two")
}

@Test func splitWordsAreJoined() {
    #expect(Lines.unwrap(["a recog-", "nised word"]) == "a recognised word")
    #expect(Lines.unwrap(["5 -", "x"]) == "5 - x")
    #expect(Lines.unwrap(["Jean-", "Paul"]) == "Jean- Paul")
}

@Test func nothing() {
    #expect(Lines.text([], keepBreaks: true) == "" && Lines.text([], keepBreaks: false) == "")
}

@Test func preview() {
    #expect(Lines.preview(" a\n b ") == "a b")
    let long = Lines.preview(String(repeating: "ğ", count: 900))
    #expect(long.count == 90 && long.hasSuffix("\u{2026}"))
}

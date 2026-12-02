import Testing
@testable import ClipShelfCore

@Test func newestFirstWithoutDuplicates() {
    var s = Shelf()
    for t in ["a", "b", "a"] { s.add(t) }
    #expect(s.items == ["a", "b"])
}

@Test func emptyAndHugeTextsAreIgnored() {
    var s = Shelf()
    #expect(!s.add(" \n\t") && !s.add(String(repeating: "x", count: Shelf.maxLength + 1)) && s.add(String(repeating: "x", count: Shelf.maxLength)))
    #expect(s.items.count == 1)
}

@Test func capacity() {
    var s = Shelf()
    for n in 0..<100 { s.add("\(n)") }
    #expect(s.items.count == Shelf.capacity && s.items.first == "99")
    s.clear()
    #expect(s.items.isEmpty)
}

@Test func secretsAreNotKept() {
    #expect(Shelf.mayKeep(types: ["public.utf8-plain-text"]))
    for t in Shelf.privateTypes { #expect(!Shelf.mayKeep(types: ["public.utf8-plain-text", t])) }
}

@Test func titles() {
    #expect(Shelf.title("  one\n two\tthree ") == "one two three")
    let long = Shelf.title(String(repeating: "ç", count: 500))
    #expect(long.count == 60 && long.hasSuffix("\u{2026}"))
}

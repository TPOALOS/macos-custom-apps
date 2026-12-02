import AppKit
import Carbon.HIToolbox
import Testing
@testable import Common

private let standard = Shortcut(key: kVK_ANSI_D, modifiers: controlKey | optionKey)

@Test func oneModifierIsNotEnough() {
    #expect(standard.isUsable && Shortcut(key: kVK_F5, modifiers: 0).isUsable)
    #expect(!Shortcut(key: kVK_ANSI_C, modifiers: cmdKey).isUsable && !Shortcut(key: kVK_ANSI_C, modifiers: 0).isUsable)
}

@Test func modifiersFromAnEvent() {
    let s = Shortcut(key: kVK_Space, flags: [.command, .shift, .capsLock])
    #expect(s.modifiers == cmdKey | shiftKey && s.flags == [.command, .shift] && s.modifierText == "\u{21E7}\u{2318}")
}

@Test func stored() throws {
    let other = Shortcut(key: kVK_F6, modifiers: 0)
    #expect(HotKey.load(nil, standard: standard) == standard)
    #expect(HotKey.load(Data(), standard: standard) == nil)
    #expect(HotKey.load(try JSONEncoder().encode(other), standard: standard) == other)
    #expect(HotKey.load(Data("x".utf8), standard: standard) == standard)
    #expect(HotKey.load(try JSONEncoder().encode(Shortcut(key: 1, modifiers: 0)), standard: standard) == standard)
}

@MainActor @Test func names() {
    #expect(Shortcut(key: kVK_Space, modifiers: controlKey | optionKey).text == "\u{2303}\u{2325}Space")
    #expect(Shortcut(key: kVK_F5, modifiers: 0).text == "F5")
    #expect(Keyboard.key(for: "v").flatMap(Keyboard.character) == "v")
}

@Test func themeAlwaysHasAColour() {
    #expect(Theme.accent(nil).id == "graphite" && Theme.accent("nonsense").id == "graphite" && Theme.accent("sage").id == "sage")
    #expect(Set(Theme.accents.map(\.id)).count == Theme.accents.count)
}

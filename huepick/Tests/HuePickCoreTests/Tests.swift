import Testing
@testable import HuePickCore

@Test func formats() {
    let h = Hue(r: 255, g: 122, b: 89)
    #expect(h.hex == "#FF7A59" && h.rgb == "rgb(255, 122, 89)" && h.hsl == "hsl(12, 100%, 67%)")
    #expect(h.swiftUI == "Color(red: 1.000, green: 0.478, blue: 0.349)")
    #expect(Format.allCases.map { $0.text(h) } == [h.hex, h.rgb, h.hsl, h.swiftUI])
}

@Test func hslOfGreysAndCorners() {
    #expect(Hue.black.hsl == "hsl(0, 0%, 0%)" && Hue.white.hsl == "hsl(0, 0%, 100%)")
    #expect(Hue(r: 0, g: 255, b: 0).hsl == "hsl(120, 100%, 50%)" && Hue(r: 0, g: 0, b: 255).hsl == "hsl(240, 100%, 50%)")
    #expect(Hue(r: 255, g: 0, b: 1).hsl == "hsl(0, 100%, 50%)")          // 359.8 degrees, not 360
}

@Test func outOfRangeIsCut() {
    #expect(Hue(red: 1.2, green: -0.1, blue: 0.5) == Hue(r: 255, g: 0, b: 128))
    #expect(Hue(red: .nan, green: .infinity, blue: 1) == Hue(r: 0, g: 0, b: 255))
}

@Test func contrast() {
    #expect(Hue.white.contrastText(with: .black) == "21.0" && Hue.white.contrastText(with: .white) == "1.0")
    #expect(Hue(r: 0x77, g: 0x77, b: 0x77).contrastText(with: .white) == "4.4")       // 4.48 is no pass
    #expect(Hue(r: 0x76, g: 0x76, b: 0x76).contrastText(with: .white) == "4.5")
}

@Test func palette() {
    var p = Palette()
    for n in 0..<20 { p.add(Hue(r: n, g: 0, b: 0)) }
    p.add(Hue(r: 15, g: 0, b: 0))
    #expect(p.colours.count == 12 && p.colours.first?.r == 15 && Set(p.colours).count == 12)
    p.capacity = 6
    #expect(p.colours.count == 6 && p.colours.first?.r == 15)
}

@Test func hexStyles() {
    let h = Hue(r: 255, g: 122, b: 89)
    #expect(Format.hex.text(h, lowercase: true) == "#ff7a59" && Format.hex.text(h, bare: true) == "FF7A59" && Format.hex.text(h, lowercase: true, bare: true) == "ff7a59")
    #expect(Format.rgb.text(h, lowercase: true, bare: true) == h.rgb)
}

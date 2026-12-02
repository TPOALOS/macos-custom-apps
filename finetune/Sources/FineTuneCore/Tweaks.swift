/// The settings that can be changed. Only looks and habits: nothing that protects the Mac.
public enum Tweaks {
    public struct Group: Identifiable, Sendable {
        public let id: String
        public let tweaks: [Tweak]
    }

    private static let dock = Domain.app("com.apple.dock"), finder = Domain.app("com.apple.finder"), shots = Domain.app("com.apple.screencapture")
    private static let standard = Option("As macOS has it", nil)

    public static let groups = [
        Group(id: "Dock", tweaks: [
            Tweak("dock.autohide", "Hide the Dock by itself", dock, "autohide", .toggle(standard: false), .dock),
            Tweak("dock.delay", "Wait before it appears", dock, "autohide-delay", .choice([standard, Option("None", .double(0)), Option("Short", .double(0.2)), Option("Long", .double(0.8))]), .dock),
            Tweak("dock.speed", "Speed of hiding", dock, "autohide-time-modifier", .choice([standard, Option("At once", .double(0)), Option("Fast", .double(0.25)), Option("Slow", .double(1))]), .dock),
            Tweak("dock.side", "Place", dock, "orientation", .choice([standard, Option("Bottom", .string("bottom")), Option("Left", .string("left")), Option("Right", .string("right"))]), .dock),
            Tweak("dock.size", "Size of the icons", dock, "tilesize", .choice([standard, Option("Small", .int(36)), Option("Medium", .int(48)), Option("Large", .int(64)), Option("Very large", .int(80))]), .dock),
            Tweak("dock.magnify", "Grow under the pointer", dock, "magnification", .toggle(standard: false), .dock),
            Tweak("dock.recent", "Show recent apps", dock, "show-recents", .toggle(standard: true), .dock),
            Tweak("dock.running", "Show only running apps", dock, "static-only", .toggle(standard: false), .dock),
            Tweak("dock.dim", "Dim the icons of hidden apps", dock, "showhidden", .toggle(standard: false), .dock),
            Tweak("dock.effect", "Minimise windows with", dock, "mineffect", .choice([standard, Option("Genie", .string("genie")), Option("Scale", .string("scale")), Option("Suck", .string("suck"))]), .dock),
            Tweak("dock.into", "Minimise into the icon of the app", dock, "minimize-to-application", .toggle(standard: false), .dock),
        ]),
        Group(id: "Spaces", tweaks: [
            Tweak("spaces.order", "Put the latest space first", dock, "mru-spaces", .toggle(standard: true), .dock),
            Tweak("spaces.group", "Group windows by app in Mission Control", dock, "expose-group-apps", .toggle(standard: false), .dock),
        ]),
        Group(id: "Finder", tweaks: [
            Tweak("finder.hidden", "Show hidden files", finder, "AppleShowAllFiles", .toggle(standard: false), .finder),
            Tweak("finder.extensions", "Show all file extensions", .global, "AppleShowAllExtensions", .toggle(standard: false), .finder),
            Tweak("finder.warning", "Warn before changing an extension", finder, "FXEnableExtensionChangeWarning", .toggle(standard: true), .finder),
            Tweak("finder.path", "Show the path bar", finder, "ShowPathbar", .toggle(standard: false), .finder),
            Tweak("finder.status", "Show the status bar", finder, "ShowStatusBar", .toggle(standard: false), .finder),
            Tweak("finder.folders", "Folders first when sorted by name", finder, "_FXSortFoldersFirst", .toggle(standard: false), .finder),
            Tweak("finder.search", "Search first in", finder, "FXDefaultSearchScope", .choice([standard, Option("This Mac", .string("SCev")), Option("The open folder", .string("SCcf")), Option("The last place", .string("SCsp"))]), .finder),
            Tweak("finder.desktop", "Show icons on the desktop", finder, "CreateDesktop", .toggle(standard: true), .finder),
            Tweak("finder.network", "Leave no .DS_Store files on network drives", .app("com.apple.desktopservices"), "DSDontWriteNetworkStores", .toggle(standard: false), .login),
        ]),
        Group(id: "Screenshots", tweaks: [
            Tweak("shot.type", "Save as", shots, "type", .choice([standard, Option("PNG", .string("png")), Option("JPEG", .string("jpg")), Option("HEIC", .string("heic")), Option("PDF", .string("pdf"))])),
            Tweak("shot.place", "Save to", shots, "location", .choice([standard, Option("Desktop", .string("~/Desktop")), Option("Documents", .string("~/Documents")), Option("Pictures", .string("~/Pictures")), Option("Downloads", .string("~/Downloads"))])),
            Tweak("shot.shadow", "Without the shadow of the window", shots, "disable-shadow", .toggle(standard: false)),
            Tweak("shot.preview", "Show the small preview", shots, "show-thumbnail", .toggle(standard: true)),
        ]),
        Group(id: "Typing", tweaks: [
            Tweak("type.hold", "Offer accents while a key is held", .global, "ApplePressAndHoldEnabled", .toggle(standard: true), .login, note: "Off: the key repeats"),
            Tweak("type.repeat", "Speed of repeating", .global, "KeyRepeat", .choice([standard, Option("Normal", .int(6)), Option("Fast", .int(2)), Option("Very fast", .int(1))]), .login),
            Tweak("type.delay", "Wait before repeating", .global, "InitialKeyRepeat", .choice([standard, Option("Long", .int(35)), Option("Normal", .int(25)), Option("Short", .int(15)), Option("Very short", .int(10))]), .login),
            Tweak("type.spelling", "Correct spelling", .global, "NSAutomaticSpellingCorrectionEnabled", .toggle(standard: true), .login),
            Tweak("type.capitals", "Begin sentences with a capital", .global, "NSAutomaticCapitalizationEnabled", .toggle(standard: true), .login),
            Tweak("type.quotes", "Curly quotes", .global, "NSAutomaticQuoteSubstitutionEnabled", .toggle(standard: true), .login),
            Tweak("type.dashes", "Long dashes", .global, "NSAutomaticDashSubstitutionEnabled", .toggle(standard: true), .login),
            Tweak("type.period", "Full stop after two spaces", .global, "NSAutomaticPeriodSubstitutionEnabled", .toggle(standard: true), .login),
        ]),
        Group(id: "Windows and menu bar", tweaks: [
            Tweak("look.scroll", "Scroll bars", .global, "AppleShowScrollBars", .choice([standard, Option("Automatic", .string("Automatic")), Option("While scrolling", .string("WhenScrolling")), Option("Always", .string("Always"))]), .login),
            Tweak("look.sidebar", "Size of sidebar icons", .global, "NSTableViewDefaultSizeMode", .choice([standard, Option("Small", .int(1)), Option("Medium", .int(2)), Option("Large", .int(3))]), .login),
            Tweak("look.tint", "Tint windows with the wallpaper", .global, "AppleReduceDesktopTinting", .choice([standard, Option("Yes", .bool(false)), Option("No", .bool(true))]), .login),
            Tweak("look.open", "Animate opening windows", .global, "NSAutomaticWindowAnimationsEnabled", .toggle(standard: true), .login),
            Tweak("look.drag", "Move windows with \u{2303}\u{2318} and a drag anywhere", .global, "NSWindowShouldDragOnGesture", .toggle(standard: false), .login),
            Tweak("bar.spacing", "Space between menu bar icons", .thisMac, "NSStatusItemSpacing", .choice([standard, Option("Narrow", .int(10)), Option("Very narrow", .int(6))]), .login),
            Tweak("bar.padding", "Space around a menu bar icon", .thisMac, "NSStatusItemSelectionPadding", .choice([standard, Option("Narrow", .int(8)), Option("Very narrow", .int(4))]), .login),
        ]),
    ]

    public static let all = groups.flatMap(\.tweaks)
    public static func find(_ id: String) -> Tweak { all.first { $0.id == id }! }
}

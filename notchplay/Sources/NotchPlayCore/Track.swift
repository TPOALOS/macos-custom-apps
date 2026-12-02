import Foundation

public enum Player: String, CaseIterable, Sendable {
    case spotify, music

    public var bundleID: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    public var name: String { self == .spotify ? "Spotify" : "Music" }
    /// Posted by the player itself whenever something starts, pauses or changes.
    public var notification: String { self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo" }
}

public struct Track: Equatable, Sendable {
    public var player: Player
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var playing: Bool
    /// Position at `stamp`; nil when the player did not say.
    public var position: TimeInterval?
    public var stamp: Date

    public init(player: Player, title: String, artist: String, album: String, duration: TimeInterval, playing: Bool, position: TimeInterval?, stamp: Date) {
        self.player = player
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.playing = playing
        self.position = position
        self.stamp = stamp
    }

    /// Same song, whatever its state.
    public func isSameSong(as other: Track?) -> Bool {
        guard let other else { return false }
        return player == other.player && title == other.title && artist == other.artist && album == other.album
    }

    public func position(at now: Date) -> TimeInterval? {
        guard let position else { return nil }
        let p = playing ? position + max(0, now.timeIntervalSince(stamp)) : position
        return duration > 0 ? min(max(0, p), duration) : max(0, p)
    }

    /// Shown at once when the button is pressed; the player confirms a moment later.
    public func toggled(at now: Date) -> Track {
        var t = self
        t.position = position(at: now)
        t.stamp = now
        t.playing.toggle()
        return t
    }

    public func progress(at now: Date) -> Double? {
        guard duration > 0, let p = position(at: now) else { return nil }
        return p / duration
    }
}

public enum Parser {
    /// Reads the notification of a player. nil means: nothing to show (stopped, or no title).
    public static func track(player: Player, info: [AnyHashable: Any], now: Date) -> Track? {
        let state = (info["Player State"] as? String ?? "").lowercased()
        let title = (info["Name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard state == "playing" || state == "paused", !title.isEmpty else { return nil }
        let ms = number(info[player == .spotify ? "Duration" : "Total Time"]) ?? 0
        return Track(player: player, title: title, artist: info["Artist"] as? String ?? "", album: info["Album"] as? String ?? "",
                     duration: max(0, ms / 1000), playing: state == "playing", position: number(info["Playback Position"]), stamp: now)
    }

    static func number(_ value: Any?) -> Double? {
        let d: Double?
        if let n = value as? NSNumber { d = n.doubleValue } else if let s = value as? String { d = Double(s) } else { d = nil }
        guard let d, d.isFinite else { return nil }
        return d
    }

    public static let separator = "\u{1F}"

    /// Reads the answer of `Scripts.state`: state, title, artist, album, duration (ms), position (ms).
    public static func track(player: Player, scriptOutput: String, now: Date) -> Track? {
        let f = scriptOutput.trimmingCharacters(in: .newlines).components(separatedBy: separator)
        guard f.count == 6, f[0] == "playing" || f[0] == "paused", !f[1].isEmpty else { return nil }
        guard let duration = Double(f[4]), let position = Double(f[5]), duration.isFinite, position.isFinite else { return nil }
        return Track(player: player, title: f[1], artist: f[2], album: f[3], duration: max(0, duration / 1000), playing: f[0] == "playing",
                     position: max(0, position / 1000), stamp: now)
    }

    /// Spotify names a web address for its cover. Only its own image servers are accepted.
    public static func artworkURL(_ text: String) -> URL? {
        guard let u = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), u.scheme == "https", u.user == nil, u.port == nil,
              let host = u.host?.lowercased(), host == "i.scdn.co" || host.hasSuffix(".spotifycdn.com") else { return nil }
        return u
    }

    /// Music answers with its cover as «data tdta0123ABCD».
    public static func artworkData(_ text: String, limit: Int = 8_000_000) -> Data? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("«data "), t.hasSuffix("»") else { return nil }
        let hex = Array(t.dropFirst(6).dropLast().dropFirst(4).utf8)
        guard !hex.isEmpty, hex.count % 2 == 0, hex.count / 2 <= limit else { return nil }
        func nibble(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: return c - 48
            case 65...70: return c - 55
            case 97...102: return c - 87
            default: return nil
            }
        }
        var out = Data(capacity: hex.count / 2)
        for i in stride(from: 0, to: hex.count, by: 2) {
            guard let a = nibble(hex[i]), let b = nibble(hex[i + 1]) else { return nil }
            out.append(a << 4 | b)
        }
        return out
    }

    public static func clock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < 360_000 else { return "0:00" }
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// AppleScript sent to the players. All of it is fixed text: nothing from a song or the user is ever put into a script.
public enum Scripts {
    public static func state(_ p: Player) -> String {
        // Milliseconds as whole numbers, because AppleScript writes decimals in the user's language (12,5).
        let duration = p == .spotify ? "(duration of t) as integer" : "((duration of t) * 1000) as integer"
        return """
        if application "\(p.name)" is not running then return "stopped"
        tell application "\(p.name)"
            set s to (player state as text)
            if s is not "playing" and s is not "paused" then return "stopped"
            set t to current track
            set d to character id 31
            return s & d & (name of t) & d & (artist of t) & d & (album of t) & d & (\(duration)) & d & ((player position * 1000) as integer)
        end tell
        """
    }

    public static func artwork(_ p: Player) -> String {
        guarded(p, p == .spotify ? "return artwork url of current track" : "return raw data of artwork 1 of current track")
    }

    public enum Command: String, CaseIterable, Sendable { case playPause = "playpause", next = "next track", previous = "previous track" }

    public static func command(_ c: Command, _ p: Player) -> String { guarded(p, c.rawValue) }

    /// A player that has quit meanwhile must not be started again by the question.
    static func guarded(_ p: Player, _ what: String) -> String {
        "if application \"\(p.name)\" is running then tell application \"\(p.name)\" to \(what)"
    }
}

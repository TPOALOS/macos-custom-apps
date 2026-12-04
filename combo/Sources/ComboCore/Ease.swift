import Foundation

/// Finding a command by a few letters: whole words first, then starts of words, then anywhere.
public enum Finder {
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
            .replacingOccurrences(of: "ı", with: "i")
    }

    /// 0: no match; higher is better.
    public static func score(_ query: String, title: String, detail: String = "") -> Int {
        let q = fold(query).split(separator: " ").map(String.init)
        guard !q.isEmpty else { return 1 }
        let t = fold(title), d = fold(detail)
        let words = (t + " " + d).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        var total = 0
        for part in q {
            if t.hasPrefix(part) { total += 100 }
            else if words.contains(where: { $0 == part }) { total += 60 }
            else if words.contains(where: { $0.hasPrefix(part) }) { total += 40 }
            else if t.contains(part) { total += 20 }
            else if d.contains(part) { total += 10 }
            else { return 0 }
        }
        return total - min(30, title.count / 4)          // short titles win a tie
    }

    /// Indexes of the matches, the best first; ties keep their order.
    public static func rank(_ query: String, _ items: [(title: String, detail: String)]) -> [Int] {
        items.indices.map { ($0, score(query, title: items[$0].title, detail: items[$0].detail)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .map(\.0)
    }
}

/// Version numbers such as 0.12.1, compared number by number.
public struct Version: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]
    public init?(_ s: String) {
        let t = s.hasPrefix("combo-v") ? String(s.dropFirst(7)) : s.hasPrefix("v") ? String(s.dropFirst()) : s
        let p = t.split(separator: ".").map { Int($0) }
        guard !p.isEmpty, p.count <= 4, p.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        parts = p.map { $0! }
    }
    public static func < (a: Version, b: Version) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }
    public static func == (a: Version, b: Version) -> Bool { !(a < b) && !(b < a) }
    public var description: String { parts.map(String.init).joined(separator: ".") }

    /// From the list of releases GitHub gives: the newest finished Combo, if it is newer than `than`.
    public static func newer(in json: Data, than: Version) -> (version: Version, page: String)? {
        guard let list = try? JSONSerialization.jsonObject(with: json) as? [[String: Any]] else { return nil }
        let found = list.compactMap { r -> (Version, String)? in
            guard r["draft"] as? Bool == false, r["prerelease"] as? Bool == false,
                  let tag = r["tag_name"] as? String, tag.hasPrefix("combo-v"), let v = Version(tag),
                  let page = r["html_url"] as? String, page.hasPrefix("https://github.com/") else { return nil }
            return (v, page)
        }.max { $0.0 < $1.0 }
        guard let found, than < found.0 else { return nil }
        return (found.0, found.1)
    }
}

/// All the settings of Combo in one file, to keep or to take to another Mac.
public enum Backup {
    public static let kind = "Combo settings"
    /// Keys of the app itself that belong in a backup; everything else there is the system's.
    public static let appKeys = ["on.", "theme.", "desk.", "menuIcon", "menuQuick", "update."]

    public static func make(apps: [String: [String: Any]], app: [String: Any], version: String, now: Date) throws -> Data {
        let own = app.filter { k, _ in appKeys.contains { k.hasPrefix($0) } }
        let root: [String: Any] = ["kind": kind, "format": 1, "version": version, "made": now, "app": own, "apps": apps]
        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }

    public enum Problem: Error, Equatable { case notABackup, newerFormat }

    /// Only the apps it knows and the keys of the app itself come back.
    public static func read(_ data: Data, known: Set<String>) throws -> (apps: [String: [String: Any]], app: [String: Any], version: String) {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any], root["kind"] as? String == kind else { throw Problem.notABackup }
        guard (root["format"] as? Int ?? 0) <= 1 else { throw Problem.newerFormat }
        let apps = (root["apps"] as? [String: [String: Any]] ?? [:]).filter { known.contains($0.key) }
        let app = (root["app"] as? [String: Any] ?? [:]).filter { k, _ in appKeys.contains { k.hasPrefix($0) } }
        return (apps, app, root["version"] as? String ?? "")
    }
}

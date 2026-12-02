import CoreGraphics

/// A recognised piece of text and where it is, in Vision's coordinates: 0 to 1, the origin at the bottom left.
public struct Piece: Equatable, Sendable {
    public let text: String
    public let box: CGRect
    public init(_ text: String, _ box: CGRect) {
        self.text = text
        self.box = box
    }
}

public enum Lines {
    /// Pieces on the same height become one line, read from left to right; lines are read from top to bottom.
    public static func text(_ pieces: [Piece], keepBreaks: Bool) -> String {
        var rows: [[Piece]] = []
        for p in pieces.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, abs(first.box.midY - p.box.midY) < min(first.box.height, p.box.height) / 2 {
                rows[rows.count - 1].append(p)
            } else {
                rows.append([p])
            }
        }
        let lines = rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
        return keepBreaks ? lines.joined(separator: "\n") : unwrap(lines)
    }

    /// The beginning, in one line, to show what was copied.
    public static func preview(_ text: String, limit: Int = 90) -> String {
        let one = text.prefix(limit * 4).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return one.count > limit ? one.prefix(limit - 1) + "\u{2026}" : one
    }

    /// One paragraph. A word that was split with a hyphen at the end of a line is put together again.
    static func unwrap(_ lines: [String]) -> String {
        var out = ""
        for l in lines {
            if out.isEmpty { out = l; continue }
            let before = out.dropLast().last
            if out.last == "-", before?.isLetter == true, l.first?.isLowercase == true {
                out.removeLast()
                out += l
            } else {
                out += " " + l
            }
        }
        return out
    }
}

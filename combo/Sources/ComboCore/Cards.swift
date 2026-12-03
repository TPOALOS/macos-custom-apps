import Foundation

public struct Card: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var front: String
    public var back: String
    public var subject: String
    /// 1 to 5: how well it is known.
    public var box: Int
    public var due: Date

    public init(front: String, back: String, subject: String = "", now: Date) {
        id = UUID()
        (self.front, self.back, self.subject) = (front, back, subject)
        box = 1
        due = now
    }
}

/// Cards that come back later the better they are known (the Leitner system).
public struct Deck: Codable, Equatable, Sendable {
    public static let days: [Double] = [0, 1, 3, 7, 16]
    public static let limit = 5000
    public private(set) var cards: [Card] = []
    public init(cards: [Card] = []) { self.cards = Array(cards.prefix(Self.limit)) }

    public var subjects: [String] { Array(Set(cards.map(\.subject).filter { !$0.isEmpty })).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }

    /// The cards to learn now, those waiting longest first. nil: every subject.
    public func due(now: Date, subject: String? = nil) -> [Card] {
        cards.filter { $0.due <= now && (subject == nil || $0.subject == subject) }.sorted { $0.due < $1.due }
    }

    @discardableResult
    public mutating func add(front: String, back: String, subject: String = "", now: Date) -> Bool {
        let f = front.trimmingCharacters(in: .whitespacesAndNewlines), b = back.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty, !b.isEmpty, cards.count < Self.limit else { return false }
        cards.append(Card(front: f, back: b, subject: subject.trimmingCharacters(in: .whitespacesAndNewlines), now: now))
        return true
    }

    /// Known: one box up, and later. Not known: back to the first box, and again in this round.
    public mutating func answer(_ id: UUID, knew: Bool, now: Date) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].box = knew ? min(5, cards[i].box + 1) : 1
        cards[i].due = knew ? now.addingTimeInterval(Self.days[cards[i].box - 1] * 86400) : now
    }

    public mutating func remove(_ id: UUID) { cards.removeAll { $0.id == id } }

    /// A changed text keeps how well the card is known.
    @discardableResult
    public mutating func update(_ id: UUID, front: String, back: String, subject: String) -> Bool {
        let f = front.trimmingCharacters(in: .whitespacesAndNewlines), b = back.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty, !b.isEmpty, let i = cards.firstIndex(where: { $0.id == id }) else { return false }
        cards[i].front = f
        cards[i].back = b
        cards[i].subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return true
    }

    /// One card a line, as `lines` reads them back.
    public func text(subject: String? = nil) -> String {
        cards.filter { subject == nil || $0.subject == subject }.map { "\($0.front.replacingOccurrences(of: "\n", with: " ")) | \($0.back.replacingOccurrences(of: "\n", with: " "))" }.joined(separator: "\n")
    }

    /// One card a line: front and back apart by a tab, " | " or " ; ".
    public static func lines(_ text: String) -> [(front: String, back: String)] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            for sep in ["\t", " | ", " ; ", "|", ";"] {
                let p = line.components(separatedBy: sep)
                if p.count == 2 {
                    let f = p[0].trimmingCharacters(in: .whitespaces), b = p[1].trimmingCharacters(in: .whitespaces)
                    return f.isEmpty || b.isEmpty ? nil : (f, b)
                }
            }
            return nil
        }
    }
}

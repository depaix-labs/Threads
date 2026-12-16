import Primitives

/// A card's place in its deck's one order: a fractional index key.
///
/// A rank reads as the digits after a point, in base 62 (`0-9`, `A-Z`,
/// `a-z`). Their ASCII order is their digit order, so comparing two ranks
/// byte by byte compares their values, and a database can order them with
/// a plain byte collation (`COLLATE "C"`). There is always room between two
/// ranks, so a move rewrites only the moved card. A rank never ends in `0`:
/// "V" and "V0" would be the same place.
public struct Rank: CodableInvariant, Sendable, Hashable, Comparable, CustomStringConvertible {
    public static let limit = 128

    static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    static let base = 62

    public let raw: String

    public init(_ raw: String) throws(Rank.Error) {
        guard !raw.isEmpty else {
            throw .empty
        }
        guard raw.count <= Self.limit else {
            throw .long(raw.count)
        }
        for character in raw where Self.value(of: character) == nil {
            throw .digit(character)
        }
        guard raw.last != "0" else {
            throw .zero
        }
        self.raw = raw
    }

    private init(digits: [Int]) {
        self.raw = String(digits.map { Self.digits[$0] })
    }

    public var description: String {
        raw
    }

    public static func < (lhs: Rank, rhs: Rank) -> Bool {
        lhs.raw.utf8.lexicographicallyPrecedes(rhs.raw.utf8)
    }

    /// A rank strictly between `lower` and `upper`; `nil` is an open end.
    /// Keys grow only when the same gap is split again and again.
    public static func between(
        _ lower: Rank?,
        _ upper: Rank?
    ) throws(Rank.Error) -> Rank {
        if let lower, let upper, !(lower < upper) {
            throw .unordered(lower: lower.raw, upper: upper.raw)
        }
        let low = lower.map { Self.values($0.raw) } ?? []
        let high = upper.map { Self.values($0.raw) }
        return Rank(digits: midpoint(low, high))
    }

    /// `count` ranks in order, evenly placed after `lower`.
    public static func sequence(
        _ count: Int,
        after lower: Rank? = nil
    ) -> [Rank] {
        var ranks: [Rank] = []
        var last = lower
        for _ in 0..<max(0, count) {
            let next = Rank(digits: midpoint(last.map { values($0.raw) } ?? [], nil))
            ranks.append(next)
            last = next
        }
        return ranks
    }

    /// The digits of the point between `a` and `b` (`a < b`; a missing `b`
    /// is the end, one past the last digit). `a` reads as padded with zeros.
    static func midpoint(
        _ a: [Int],
        _ b: [Int]?
    ) -> [Int] {
        if let b {
            var shared = 0
            while shared < b.count, (shared < a.count ? a[shared] : 0) == b[shared] {
                shared += 1
            }
            if shared > 0 {
                return Array(b[0..<shared]) + midpoint(Array(a.dropFirst(shared)), Array(b.dropFirst(shared)))
            }
        }
        let low = a.first ?? 0
        let high = b?.first ?? base
        if high - low > 1 {
            return [(low + high) / 2]
        }
        if let b, b.count > 1 {
            return [b[0]]
        }
        return [low] + midpoint(Array(a.dropFirst()), nil)
    }

    static func value(
        of character: Character
    ) -> Int? {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else {
            return nil
        }
        switch scalar.value {
        case 48...57: return Int(scalar.value) - 48
        case 65...90: return Int(scalar.value) - 55
        case 97...122: return Int(scalar.value) - 61
        default: return nil
        }
    }

    static func values(
        _ raw: String
    ) -> [Int] {
        raw.compactMap { value(of: $0) }
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case empty
        case long(Int)
        case digit(Character)
        case zero
        case unordered(lower: String, upper: String)
    }
}

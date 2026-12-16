import Foundation
import Primitives

/// Someone who owns, edits or reads a deck. Opaque here: whoever uses the
/// library decides what the identifier means (a system identity, say).
public struct Person: UUIDIdentifier {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

/// Who decided something and when: a check, a close, a merge, a move.
public struct Stamp: Sendable, Codable, Hashable {
    public let at: Date
    public let by: Person

    public init(at: Date, by: Person) {
        self.at = at
        self.by = by
    }
}

/// A thread's colour, as a theme role. Kept off the urgency colours, so a
/// thread never reads as overdue or done.
public enum Hue: String, Sendable, Codable, Hashable, CaseIterable {
    case brand
    case accent
    case info
    case muted
}

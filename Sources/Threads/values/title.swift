import Foundation
import Primitives

/// The name of a deck, thread, card, subject or item: trimmed, not blank,
/// at most 120 characters.
public struct Title: CodableInvariant, Sendable, Hashable, CustomStringConvertible {
    public static let limit = 120

    public let raw: String

    public init(_ raw: String) throws(Title.Error) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw .blank
        }
        guard value.count <= Self.limit else {
            throw .long(value.count)
        }
        self.raw = value
    }

    public var description: String {
        raw
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case blank
        case long(Int)
    }
}

/// Longer text: a card's summary, an item's hint (what finishing it
/// takes). Trimmed, not blank, at most 500 characters.
public struct Note: CodableInvariant, Sendable, Hashable, CustomStringConvertible {
    public static let limit = 500

    public let raw: String

    public init(_ raw: String) throws(Note.Error) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw .blank
        }
        guard value.count <= Self.limit else {
            throw .long(value.count)
        }
        self.raw = value
    }

    public var description: String {
        raw
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case blank
        case long(Int)
    }
}

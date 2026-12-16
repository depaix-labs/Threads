import Foundation
import Primitives

/// What kind of record a reference points at, named by the system that
/// holds it: lowercase words joined by dots (`crm.client`, `billing.invoice`).
public struct SourceKey: CodableInvariant, Sendable, Hashable, CustomStringConvertible {
    public static let limit = 64

    public let raw: String

    public init(_ raw: String) throws(SourceKey.Error) {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let words = parts.allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x5F }
        }
        guard parts.count >= 2, words, raw.utf8.count <= Self.limit else {
            throw .malformed(raw)
        }
        self.raw = raw
    }

    public var description: String {
        raw
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case malformed(String)
    }
}

/// A record in another system that a card or item is about. The deck keeps
/// only the pointer; the source says what it is now, and whether the
/// reader may see it.
public struct Reference: CodableInvariant, Sendable, Hashable {
    public static let limit = 200

    public struct Raw: Sendable, Codable, Hashable {
        public var source: String
        public var key: String

        public init(source: String, key: String) {
            self.source = source
            self.key = key
        }
    }

    public let source: SourceKey
    public let key: String

    public init(_ raw: Raw) throws(Reference.Error) {
        let source: SourceKey
        do {
            source = try SourceKey(raw.source)
        } catch {
            throw .source(error)
        }
        let key = raw.key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.count <= Self.limit else {
            throw .key(raw.key)
        }
        self.source = source
        self.key = key
    }

    public var raw: Raw {
        Raw(source: source.raw, key: key)
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case source(SourceKey.Error)
        case key(String)
    }
}

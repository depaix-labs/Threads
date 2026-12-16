import Foundation
import Primitives

public extension Deck {
    /// A line of cards. One main thread per deck; side threads run beside
    /// it for other concerns, fork from a main card and merge back into
    /// the main card they block.
    struct Thread: Sendable, Codable, Hashable {
        public let id: Identifier
        public var title: Title
        public var hue: Hue
        public var role: Role
        /// People besides the deck's members who see this thread's cards.
        public var shares: [Share]

        public init(
            id: Identifier,
            title: Title,
            hue: Hue,
            role: Role,
            shares: [Share] = []
        ) {
            self.id = id
            self.title = title
            self.hue = hue
            self.role = role
            self.shares = shares
        }

        public var isMain: Bool {
            role == .main
        }

        public var side: Side? {
            if case .side(let side) = role {
                return side
            }
            return nil
        }

        public struct Identifier: UUIDIdentifier {
            public let rawValue: UUID

            public init(rawValue: UUID) {
                self.rawValue = rawValue
            }
        }

        public enum Role: Sendable, Codable, Hashable {
            case main
            case side(Side)
        }

        /// Where a side thread forks from and merges back into: cards of
        /// the main thread. `merged` is set once, when its last card is done.
        public struct Side: Sendable, Codable, Hashable {
            public var branchesFrom: Card.Identifier?
            public var mergesInto: Card.Identifier?
            public var merged: Stamp?

            public init(
                branchesFrom: Card.Identifier? = nil,
                mergesInto: Card.Identifier? = nil,
                merged: Stamp? = nil
            ) {
                self.branchesFrom = branchesFrom
                self.mergesInto = mergesInto
                self.merged = merged
            }
        }
    }
}

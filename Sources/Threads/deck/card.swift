import Foundation
import Primitives

public extension Deck {
    /// One phase: what is being worked on, as subjects with checklists.
    /// Its place is its `rank` in the deck's one order; whether it is now,
    /// next or done follows from that and its checks.
    struct Card: Sendable, Codable, Hashable {
        public let id: Identifier
        public var thread: Thread.Identifier
        public var rank: Rank
        public var title: Title
        public var summary: Note?
        public var due: Due?
        /// Closed by hand: a phase can end with items still open.
        public var closed: Stamp?
        public var subjects: [Subject]
        public var references: [Reference]

        public init(
            id: Identifier,
            thread: Thread.Identifier,
            rank: Rank,
            title: Title,
            summary: Note? = nil,
            due: Due? = nil,
            closed: Stamp? = nil,
            subjects: [Subject] = [],
            references: [Reference] = []
        ) {
            self.id = id
            self.thread = thread
            self.rank = rank
            self.title = title
            self.summary = summary
            self.due = due
            self.closed = closed
            self.subjects = subjects
            self.references = references
        }

        public struct Identifier: UUIDIdentifier {
            public let rawValue: UUID

            public init(rawValue: UUID) {
                self.rawValue = rawValue
            }
        }

        /// The items that carry a check: every item without children, in
        /// reading order.
        public var leaves: [Item] {
            subjects.flatMap { $0.items.leaves }
        }

        /// Every leaf checked. A card without items is never complete by
        /// its checks; it is done when closed.
        public var isComplete: Bool {
            let leaves = leaves
            return !leaves.isEmpty && leaves.allSatisfy { $0.check != nil }
        }

        /// Closed, or every leaf checked.
        public var isDone: Bool {
            closed != nil || isComplete
        }

        /// What to do next on this card: its first unchecked leaf.
        public var nextItem: Item? {
            leaves.first { $0.check == nil }
        }
    }

    /// A heading on a card with its checklist.
    struct Subject: Sendable, Codable, Hashable {
        public let id: Identifier
        public var title: Title
        public var items: Checklist

        public init(
            id: Identifier,
            title: Title,
            items: Checklist = .empty
        ) {
            self.id = id
            self.title = title
            self.items = items
        }

        public struct Identifier: UUIDIdentifier {
            public let rawValue: UUID

            public init(rawValue: UUID) {
                self.rawValue = rawValue
            }
        }
    }

    /// One thing to do. Only items without children carry a check; a
    /// parent's state follows from its children.
    struct Item: Sendable, Codable, Hashable {
        public let id: Identifier
        public var title: Title
        /// What finishing it takes ("through the tax portal, before 31 Jan").
        public var hint: Note?
        public var check: Stamp?
        public var reference: Reference?

        public init(
            id: Identifier,
            title: Title,
            hint: Note? = nil,
            check: Stamp? = nil,
            reference: Reference? = nil
        ) {
            self.id = id
            self.title = title
            self.hint = hint
            self.check = check
            self.reference = reference
        }

        public struct Identifier: UUIDIdentifier {
            public let rawValue: UUID

            public init(rawValue: UUID) {
                self.rawValue = rawValue
            }
        }
    }
}

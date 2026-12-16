import Primitives

public extension Deck {
    /// What to store after a batch: the rows that are new or changed and
    /// the ones that are gone, per table, plus the moves to log. Flat rows,
    /// so storage needs no Threads rules; it only has to write parents
    /// before children and delete children before parents.
    struct WriteSet: Sendable, Hashable {
        public let deck: Header
        public let members: Rows<Member, Person>
        public let threads: Rows<Thread, Thread.Identifier>
        public let cards: Rows<CardRow, Card.Identifier>
        public let subjects: Rows<SubjectRow, Subject.Identifier>
        public let items: Rows<ItemRow, Item.Identifier>
        /// A card's references, as a set: a changed one is a delete and an insert.
        public let references: Rows<ReferenceRow, ReferenceRow>
        public let threadShares: Rows<ShareRow<Thread.Identifier>, ShareRow<Thread.Identifier>.Key>
        public let cardShares: Rows<ShareRow<Card.Identifier>, ShareRow<Card.Identifier>.Key>
        public let moves: [Move]

        /// The deck's own row. Always written: its version moves on.
        public struct Header: Sendable, Hashable {
            public let id: Identifier
            public let title: Title
            public let context: SourceKey?
            public let owner: Person
            public let version: Int
        }

        public struct Rows<Row: Sendable & Hashable, Key: Sendable & Hashable>: Sendable, Hashable {
            public let upserts: [Row]
            public let deletes: [Key]

            public var isEmpty: Bool {
                upserts.isEmpty && deletes.isEmpty
            }
        }

        public struct CardRow: Sendable, Hashable {
            public let id: Card.Identifier
            public let thread: Thread.Identifier
            public let rank: Rank
            public let title: Title
            public let summary: Note?
            public let due: Due?
            public let closed: Stamp?
        }

        public struct SubjectRow: Sendable, Hashable {
            public let id: Subject.Identifier
            public let card: Card.Identifier
            public let position: Int
            public let title: Title
        }

        /// An item with its place: its subject, its parent (none at the top)
        /// and its position among its siblings.
        public struct ItemRow: Sendable, Hashable {
            public let id: Item.Identifier
            public let subject: Subject.Identifier
            public let parent: Item.Identifier?
            public let position: Int
            public let title: Title
            public let hint: Note?
            public let check: Stamp?
            public let reference: Reference?
            public let assignee: Person?
        }

        public struct ReferenceRow: Sendable, Hashable {
            public let card: Card.Identifier
            public let reference: Reference
        }

        /// A thread or card shared with someone.
        public struct ShareRow<Target: Sendable & Hashable>: Sendable, Hashable {
            public let target: Target
            public let person: Person
            public let role: Member.Role

            public var key: Key {
                Key(target: target, person: person)
            }

            public struct Key: Sendable, Hashable {
                public let target: Target
                public let person: Person
            }
        }

        /// Everything of `next` that differs from `previous`; with no
        /// previous deck, everything (a new deck).
        public init(
            from previous: Deck?,
            to next: Deck,
            moves: [Move] = []
        ) {
            let before = previous.map(Self.rows) ?? Flat()
            let after = Self.rows(next)
            self.deck = Header(id: next.id, title: next.title, context: next.context, owner: next.owner, version: next.version)
            self.members = Self.diff(before.members, after.members, key: \.person)
            self.threads = Self.diff(before.threads, after.threads, key: \.id)
            self.cards = Self.diff(before.cards, after.cards, key: \.id)
            self.subjects = Self.diff(before.subjects, after.subjects, key: \.id)
            self.items = Self.diff(before.items, after.items, key: \.id)
            self.references = Self.diff(before.references, after.references, key: { $0 })
            self.threadShares = Self.diff(before.threadShares, after.threadShares, key: \.key)
            self.cardShares = Self.diff(before.cardShares, after.cardShares, key: \.key)
            self.moves = moves
        }

        struct Flat {
            var members: [Member] = []
            var threads: [Thread] = []
            var cards: [CardRow] = []
            var subjects: [SubjectRow] = []
            var items: [ItemRow] = []
            var references: [ReferenceRow] = []
            var threadShares: [ShareRow<Thread.Identifier>] = []
            var cardShares: [ShareRow<Card.Identifier>] = []
        }

        static func rows(
            _ deck: Deck
        ) -> Flat {
            var flat = Flat(members: deck.members, threads: deck.threads)
            for thread in deck.threads {
                flat.threadShares += thread.shares.map { ShareRow(target: thread.id, person: $0.person, role: $0.role) }
            }
            for card in deck.cards {
                flat.cardShares += card.shares.map { ShareRow(target: card.id, person: $0.person, role: $0.role) }
                flat.cards.append(CardRow(id: card.id, thread: card.thread, rank: card.rank, title: card.title, summary: card.summary, due: card.due, closed: card.closed))
                flat.references += card.references.map { ReferenceRow(card: card.id, reference: $0) }
                for (position, subject) in card.subjects.enumerated() {
                    flat.subjects.append(SubjectRow(id: subject.id, card: card.id, position: position, title: subject.title))
                    flat.items += items(subject.items.raw.roots, subject: subject.id, parent: nil)
                }
            }
            return flat
        }

        static func items(
            _ nodes: [Tree<Item>.Node],
            subject: Subject.Identifier,
            parent: Item.Identifier?
        ) -> [ItemRow] {
            nodes.enumerated().flatMap { position, node in
                let item = node.value
                let row = ItemRow(id: item.id, subject: subject, parent: parent, position: position, title: item.title, hint: item.hint, check: item.check, reference: item.reference, assignee: item.assignee)
                return [row] + items(node.children, subject: subject, parent: item.id)
            }
        }

        static func diff<Row: Sendable & Hashable, Key: Sendable & Hashable>(
            _ before: [Row],
            _ after: [Row],
            key: (Row) -> Key
        ) -> Rows<Row, Key> {
            var old: [Key: Row] = [:]
            for row in before {
                old[key(row)] = row
            }
            let kept = Set(after.map(key))
            return Rows(
                upserts: after.filter { old[key($0)] != $0 },
                deletes: before.map(key).filter { !kept.contains($0) }
            )
        }
    }
}

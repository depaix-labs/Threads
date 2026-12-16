import Foundation
import Primitives

/// A focused task deck: one main thread, the side threads beside it, and
/// their cards in one order across the deck.
///
/// A deck is checked as a whole, so a value of it is a valid deck:
/// - exactly one main thread, and every card on a thread of the deck;
/// - every identifier used once, every rank used once;
/// - a side thread forks from and merges into cards of the main thread,
///   and each of its open cards ranks above the card it merges into, so
///   the one order is always an order the work can happen in;
/// - a merged side thread has nothing open left;
/// - the owner is not also listed as a member, and nobody twice.
///
/// It stores what people decided (titles, ranks, checks, merges). Whether
/// a card is now or next, its urgency and what blocks it follow from that
/// and are computed, never stored.
public struct Deck: CodableInvariant, Sendable, Hashable {
    public struct Raw: Sendable, Codable, Hashable {
        public var id: Identifier
        public var title: Title
        /// Which system a deck belongs to, if any (`hondenmeesters.team`):
        /// what decides where it is listed.
        public var context: SourceKey?
        public var owner: Person
        public var members: [Member]
        public var threads: [Thread]
        public var cards: [Card]
        /// Counts the changes; a write names the version it was made on.
        public var version: Int

        public init(
            id: Identifier,
            title: Title,
            context: SourceKey? = nil,
            owner: Person,
            members: [Member] = [],
            threads: [Thread],
            cards: [Card] = [],
            version: Int = 1
        ) {
            self.id = id
            self.title = title
            self.context = context
            self.owner = owner
            self.members = members
            self.threads = threads
            self.cards = cards
            self.version = version
        }
    }

    public let raw: Raw
    /// The main thread.
    public let main: Thread

    public init(_ raw: Raw) throws(Deck.Error) {
        self.main = try Self.validate(raw)
        self.raw = raw
    }

    public var id: Identifier { raw.id }
    public var title: Title { raw.title }
    public var context: SourceKey? { raw.context }
    public var owner: Person { raw.owner }
    public var members: [Member] { raw.members }
    public var threads: [Thread] { raw.threads }
    public var version: Int { raw.version }

    /// Every card, in the deck's one order.
    public var cards: [Card] {
        raw.cards.sorted { $0.rank < $1.rank }
    }

    public struct Identifier: UUIDIdentifier {
        public let rawValue: UUID

        public init(rawValue: UUID) {
            self.rawValue = rawValue
        }
    }

    /// Someone besides the owner, who may edit the deck or only read it.
    /// The owner always edits and alone manages members.
    public struct Member: Sendable, Codable, Hashable {
        public let person: Person
        public var role: Role

        public init(person: Person, role: Role) {
            self.person = person
            self.role = role
        }

        public enum Role: String, Sendable, Codable, Hashable, CaseIterable {
            case editor
            case viewer
        }
    }

    public func thread(
        _ id: Thread.Identifier
    ) -> Thread? {
        raw.threads.first { $0.id == id }
    }

    public func card(
        _ id: Card.Identifier
    ) -> Card? {
        raw.cards.first { $0.id == id }
    }

    /// A thread's cards, in the deck's order.
    public func cards(
        in thread: Thread.Identifier
    ) -> [Card] {
        cards.filter { $0.thread == thread }
    }

    private static func validate(
        _ raw: Raw
    ) throws(Deck.Error) -> Thread {
        guard raw.version >= 0 else {
            throw .version(raw.version)
        }

        var people: Set<Person> = []
        for member in raw.members {
            guard member.person != raw.owner else {
                throw .ownerListed
            }
            guard people.insert(member.person).inserted else {
                throw .duplicateMember(member.person)
            }
        }

        try validate(raw.threads.map(\.shares) + raw.cards.map(\.shares), owner: raw.owner)

        let mains = raw.threads.filter(\.isMain)
        guard mains.count == 1, let main = mains.first else {
            throw .mainThreads(mains.count)
        }

        var threads: Set<Thread.Identifier> = []
        for thread in raw.threads {
            guard threads.insert(thread.id).inserted else {
                throw .duplicate(thread.id.rawValue)
            }
        }

        var cards: [Card.Identifier: Card] = [:]
        var ranks: Set<Rank> = []
        var subjects: Set<Subject.Identifier> = []
        var items: Set<Item.Identifier> = []
        for card in raw.cards {
            guard cards.updateValue(card, forKey: card.id) == nil else {
                throw .duplicate(card.id.rawValue)
            }
            guard threads.contains(card.thread) else {
                throw .unknownThread(card: card.id, thread: card.thread)
            }
            guard ranks.insert(card.rank).inserted else {
                throw .duplicateRank(card.rank)
            }
            for subject in card.subjects {
                guard subjects.insert(subject.id).inserted else {
                    throw .duplicate(subject.id.rawValue)
                }
                for item in subject.items.items {
                    guard items.insert(item.id).inserted else {
                        throw .duplicate(item.id.rawValue)
                    }
                }
            }
        }

        for thread in raw.threads {
            guard let side = thread.side else {
                continue
            }
            for target in [side.branchesFrom, side.mergesInto].compactMap({ $0 }) {
                guard let card = cards[target], card.thread == main.id else {
                    throw .anchor(thread: thread.id, card: target)
                }
            }
            let own = raw.cards.filter { $0.thread == thread.id }
            if side.merged != nil, let open = own.first(where: { !$0.isDone }) {
                throw .mergedOpen(thread: thread.id, card: open.id)
            }
            if let target = side.mergesInto.flatMap({ cards[$0] }) {
                if let late = own.first(where: { !$0.isDone && !($0.rank < target.rank) }) {
                    throw .mergeOrder(thread: thread.id, card: late.id)
                }
            }
        }

        return main
    }

    /// Shares go to people besides the owner, each once per thread or card.
    private static func validate(
        _ lists: [[Share]],
        owner: Person
    ) throws(Deck.Error) {
        for shares in lists {
            var people: Set<Person> = []
            for share in shares {
                guard share.person != owner else {
                    throw .ownerListed
                }
                guard people.insert(share.person).inserted else {
                    throw .duplicateMember(share.person)
                }
            }
        }
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        case version(Int)
        /// The owner is also listed as a member or in a share.
        case ownerListed
        /// Someone listed twice as a member, or twice in one share list.
        case duplicateMember(Person)
        case mainThreads(Int)
        case duplicate(UUID)
        case unknownThread(card: Card.Identifier, thread: Thread.Identifier)
        case duplicateRank(Rank)
        /// A side thread forks from or merges into something that isn't a
        /// main-thread card.
        case anchor(thread: Thread.Identifier, card: Card.Identifier)
        case mergedOpen(thread: Thread.Identifier, card: Card.Identifier)
        /// An open side card ranks at or below the card its thread merges into.
        case mergeOrder(thread: Thread.Identifier, card: Card.Identifier)
    }
}

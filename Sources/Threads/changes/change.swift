import Foundation

public extension Deck {
    /// One decision someone makes about a deck. Applied in order by
    /// `apply(_:by:at:)`; new things carry their identifiers, so whoever
    /// sends a change chooses them (UUIDv7, say) and can refer to them in
    /// the same batch.
    enum Change: Sendable, Codable, Hashable {
        case retitle(title: Title)

        case addCard(card: Card.Identifier, thread: Thread.Identifier, title: Title, after: Card.Identifier?)
        case retitleCard(card: Card.Identifier, title: Title)
        case describeCard(card: Card.Identifier, summary: Note?)
        case scheduleCard(card: Card.Identifier, due: Due?)
        case closeCard(card: Card.Identifier)
        case reopenCard(card: Card.Identifier)
        case removeCard(card: Card.Identifier)
        /// Push (down) or pull (up) past the next open card in `scope`,
        /// carrying what the merges require along.
        case moveCard(card: Card.Identifier, direction: Direction, scope: Scope)
        /// In front of the first open card in `scope`, with what it waits on.
        case makeNext(card: Card.Identifier, scope: Scope)

        case addSubject(subject: Subject.Identifier, card: Card.Identifier, title: Title)
        case retitleSubject(subject: Subject.Identifier, title: Title)
        case removeSubject(subject: Subject.Identifier)

        /// At the end of `subject`, or of `parent`'s children.
        case addItem(item: Item.Identifier, subject: Subject.Identifier, parent: Item.Identifier?, title: Title, hint: Note?)
        case retitleItem(item: Item.Identifier, title: Title)
        case hintItem(item: Item.Identifier, hint: Note?)
        case removeItem(item: Item.Identifier)
        case checkItem(item: Item.Identifier)
        case uncheckItem(item: Item.Identifier)
        /// Who does it, or nobody.
        case assignItem(item: Item.Identifier, person: Person?)

        case addSide(thread: Thread.Identifier, title: Title, hue: Hue, branchesFrom: Card.Identifier?, mergesInto: Card.Identifier?)
        case retitleThread(thread: Thread.Identifier, title: Title)
        case recolorThread(thread: Thread.Identifier, hue: Hue)
        /// Once a side thread's cards are done: it drops out of the views.
        case mergeSide(thread: Thread.Identifier)

        case attach(reference: Reference, to: Target)
        case detach(reference: Reference, from: Target)

        case addMember(person: Person, role: Member.Role)
        case setRole(person: Person, role: Member.Role)
        case removeMember(person: Person)

        /// Adds the share, or changes its role.
        case shareThread(thread: Thread.Identifier, person: Person, role: Member.Role)
        case unshareThread(thread: Thread.Identifier, person: Person)
        case shareCard(card: Card.Identifier, person: Person, role: Member.Role)
        case unshareCard(card: Card.Identifier, person: Person)
    }

    enum Direction: String, Sendable, Codable, Hashable {
        /// Earlier in the order: pull.
        case up
        /// Later in the order: push.
        case down
    }

    /// Which cards a move steps past: every card of the deck (the merged
    /// view) or only the card's own thread (its lane). Either way the move
    /// changes the one order.
    enum Scope: String, Sendable, Codable, Hashable {
        case deck
        case thread
    }

    /// What a reference is attached to.
    enum Target: Sendable, Codable, Hashable {
        case card(Card.Identifier)
        case item(Item.Identifier)
    }

    /// A card moving in the order: the move log, who moved what and when,
    /// and which cards came along.
    struct Move: Sendable, Codable, Hashable {
        public let card: Card.Identifier
        public let from: Rank
        public let to: Rank
        public let carried: [Card.Identifier]
        public let stamp: Stamp

        public init(
            card: Card.Identifier,
            from: Rank,
            to: Rank,
            carried: [Card.Identifier],
            stamp: Stamp
        ) {
            self.card = card
            self.from = from
            self.to = to
            self.carried = carried
            self.stamp = stamp
        }
    }

    /// A batch applied: the deck after it (its version one higher), the
    /// moves it made, and what to store.
    struct Outcome: Sendable, Hashable {
        public let deck: Deck
        public let moves: [Move]
        public let writes: WriteSet
    }

    /// Why a batch was not applied. A batch applies whole or not at all.
    enum Refusal: Swift.Error, Sendable, Hashable {
        /// No access that covers the change (only viewing, or none).
        case denied(Person)
        /// Only the owner manages members and shares.
        case ownerOnly
        case unknownCard(Card.Identifier)
        case unknownThread(Thread.Identifier)
        case unknownSubject(Subject.Identifier)
        case unknownItem(Item.Identifier)
        case unknownMember(Person)
        case unknownShare(Person)
        case unknownReference(Reference)
        /// An identifier the deck already uses.
        case taken(UUID)
        case memberTaken(Person)
        /// Done cards stay where they are: they are history.
        case finished(Card.Identifier)
        /// No open card to step past in that direction.
        case edge(Card.Identifier)
        case alreadyNext(Card.Identifier)
        /// Only items without children are checked.
        case parent(Item.Identifier)
        case mainThread(Thread.Identifier)
        /// A side thread merges only when its cards are done.
        case open(Thread.Identifier)
        /// A side thread forks from or merges into this card.
        case anchored(Card.Identifier)
        case checklist(Checklist.Error)
        case rank(Rank.Error)
        /// The batch would leave the deck invalid.
        case invalid(Deck.Error)
    }
}

public extension Deck {
    /// What someone may do with a deck, a card or an item, strongest first.
    enum Access: Int, Sendable, Hashable, Comparable {
        /// Everything, and alone manages members and shares.
        case owner = 4
        /// Changes what the access covers.
        case editor = 3
        /// Reads what the access covers.
        case viewer = 2
        /// Checks the one item assigned to them, and reads its card.
        case assignee = 1

        public static func < (lhs: Access, rhs: Access) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        /// Edits what it covers.
        public var edits: Bool {
            self >= .editor
        }

        init(_ role: Member.Role) {
            switch role {
            case .editor: self = .editor
            case .viewer: self = .viewer
            }
        }
    }

    /// What someone sees of a deck.
    enum Visibility: Sendable, Hashable {
        /// All of it, as owner or member.
        case deck(Access)
        /// Only these cards (shared, or on a shared thread) and these items
        /// (assigned to them), each on its own.
        case shared(cards: [Card.Identifier], items: [Item.Identifier])
    }

    /// The deck as a whole: owner or member, or `nil`.
    func access(
        for person: Person
    ) -> Access? {
        raw.access(for: person)
    }

    func access(
        for person: Person,
        to thread: Thread.Identifier
    ) -> Access? {
        raw.access(for: person, to: thread)
    }

    func access(
        for person: Person,
        to card: Card.Identifier
    ) -> Access? {
        raw.access(for: person, to: card)
    }

    func access(
        for person: Person,
        to item: Item.Identifier
    ) -> Access? {
        raw.access(for: person, to: item)
    }

    /// What `person` sees, or `nil` when nothing here is theirs.
    func visibility(
        for person: Person
    ) -> Visibility? {
        if let access = access(for: person) {
            return .deck(access)
        }
        let cards = self.cards.filter { raw.access(for: person, to: $0.id).map { $0 >= .viewer } == true }.map(\.id)
        let items = self.cards
            .flatMap { card in card.subjects.flatMap(\.items.items) }
            .filter { $0.assignee == person }
            .map(\.id)
        guard !cards.isEmpty || !items.isEmpty else {
            return nil
        }
        return .shared(cards: cards, items: items)
    }
}

extension Deck.Raw {
    func access(
        for person: Person
    ) -> Deck.Access? {
        if person == owner {
            return .owner
        }
        return members.first { $0.person == person }.map { Deck.Access($0.role) }
    }

    func access(
        for person: Person,
        to thread: Deck.Thread.Identifier
    ) -> Deck.Access? {
        let shared = threads.first { $0.id == thread }?.shares.first { $0.person == person }.map { Deck.Access($0.role) }
        return [access(for: person), shared].compactMap { $0 }.max()
    }

    func access(
        for person: Person,
        to card: Deck.Card.Identifier
    ) -> Deck.Access? {
        guard let found = cards.first(where: { $0.id == card }) else {
            return nil
        }
        let shared = found.shares.first { $0.person == person }.map { Deck.Access($0.role) }
        return [access(for: person, to: found.thread), shared].compactMap { $0 }.max()
    }

    func access(
        for person: Person,
        to item: Deck.Item.Identifier
    ) -> Deck.Access? {
        for card in cards {
            for subject in card.subjects {
                if let found = subject.items.items.first(where: { $0.id == item }) {
                    let assigned: Deck.Access? = found.assignee == person ? .assignee : nil
                    return [access(for: person, to: card.id), assigned].compactMap { $0 }.max()
                }
            }
        }
        return nil
    }
}

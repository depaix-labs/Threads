public extension Deck {
    /// What to work on now: a card and, when it has one, its first
    /// unchecked item.
    struct Focus: Sendable, Hashable {
        public let card: Card
        public let item: Item?
    }

    /// The main thread's now card, or, while side threads block it, the
    /// first of their open cards. Nothing when the main thread is done.
    var focus: Focus? {
        guard let now = cards(in: main.id).first(where: { !$0.isDone }) else {
            return nil
        }
        let card = blockers(of: now).first ?? now
        return Focus(card: card, item: card.nextItem)
    }
}

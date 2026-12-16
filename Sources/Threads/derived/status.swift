public extension Deck {
    /// Where a card stands in its own thread.
    enum Status: String, Sendable, Codable, Hashable {
        /// Done: closed, or every leaf checked.
        case done
        /// The thread's first open card: what that thread is on.
        case now
        /// Open, after the thread's now card.
        case next
    }

    func status(
        of card: Card
    ) -> Status {
        if card.isDone {
            return .done
        }
        let now = cards(in: card.thread).first { !$0.isDone }
        return now?.id == card.id ? .now : .next
    }

    /// Every card of the thread done.
    func isDone(
        _ thread: Thread.Identifier
    ) -> Bool {
        cards(in: thread).allSatisfy(\.isDone)
    }

    /// The side threads merging into `card` that still have open cards.
    func blockingThreads(
        of card: Card
    ) -> [Thread] {
        threads.filter { thread in
            thread.side?.mergesInto == card.id && !isDone(thread.id)
        }
    }

    /// The open cards of the side threads merging into `card`, in order:
    /// what has to happen first. A pull brings them along.
    func blockers(
        of card: Card
    ) -> [Card] {
        let threads = Set(blockingThreads(of: card).map(\.id))
        return cards.filter { threads.contains($0.thread) && !$0.isDone }
    }

    /// The main card this card's side thread merges into, while it's open:
    /// what waits on this card. A push takes it along.
    func dependents(
        of card: Card
    ) -> [Card] {
        guard
            let target = thread(card.thread)?.side?.mergesInto.flatMap({ self.card($0) }),
            !target.isDone
        else {
            return []
        }
        return [target]
    }

    /// A thread's priority: the rank of its first open card. A thread with
    /// nothing open has none.
    func priority(
        of thread: Thread.Identifier
    ) -> Rank? {
        cards(in: thread).first { !$0.isDone }?.rank
    }
}

extension Editing {
    /// Swaps the card with the next open card in `scope` in that direction.
    /// Cards that come along anyway (its blockers on a pull, what waits on
    /// it on a push) are stepped past, so a card and its blockers move as
    /// one block. In a thread's scope the other threads keep their places.
    mutating func move(
        _ id: Deck.Card.Identifier,
        direction: Deck.Direction,
        scope: Deck.Scope
    ) throws(Deck.Refusal) {
        let deck = try current()
        guard let card = deck.card(id) else {
            throw .unknownCard(id)
        }
        guard !card.isDone else {
            throw .finished(id)
        }
        let order = deck.cards
        let list = scope == .deck ? order : order.filter { $0.thread == card.thread }
        let along = Set(Self.along(card, in: deck, direction: direction).map(\.id))
        let step = direction == .up ? -1 : 1
        guard let at = list.firstIndex(where: { $0.id == id }) else {
            throw .unknownCard(id)
        }
        var other = at + step
        while list.indices.contains(other), list[other].isDone || along.contains(list[other].id) {
            other += step
        }
        guard list.indices.contains(other) else {
            throw .edge(id)
        }

        var sequence = order.map(\.id)
        guard
            let a = sequence.firstIndex(of: id),
            let b = sequence.firstIndex(of: list[other].id)
        else {
            throw .unknownCard(id)
        }
        sequence.swapAt(a, b)
        let carried = Self.carry(&sequence, card, in: deck, direction: direction)
        try reorder(sequence, moved: id, carried: carried)
    }

    /// Puts the card in front of the first open card in `scope`, with what
    /// it waits on in front of it.
    mutating func makeNext(
        _ id: Deck.Card.Identifier,
        scope: Deck.Scope
    ) throws(Deck.Refusal) {
        let deck = try current()
        guard let card = deck.card(id) else {
            throw .unknownCard(id)
        }
        guard !card.isDone else {
            throw .finished(id)
        }
        let order = deck.cards
        let list = scope == .deck ? order : order.filter { $0.thread == card.thread }
        guard let first = list.first(where: { !$0.isDone }), first.id != id else {
            throw .alreadyNext(id)
        }
        var sequence = order.map(\.id).filter { $0 != id }
        guard let at = sequence.firstIndex(of: first.id) else {
            throw .unknownCard(first.id)
        }
        sequence.insert(id, at: at)
        let carried = Self.carry(&sequence, card, in: deck, direction: .up)
        try reorder(sequence, moved: id, carried: carried)
    }

    /// What a move of `card` takes along: its blockers when it goes up,
    /// what waits on it when it goes down.
    static func along(
        _ card: Deck.Card,
        in deck: Deck,
        direction: Deck.Direction
    ) -> [Deck.Card] {
        direction == .up ? deck.blockers(of: card) : deck.dependents(of: card)
    }

    /// Keeps the merges true after a move: the cards that must stay before
    /// (or after) the moved card are taken along, in their order. Answers
    /// which came along.
    static func carry(
        _ sequence: inout [Deck.Card.Identifier],
        _ card: Deck.Card,
        in deck: Deck,
        direction: Deck.Direction
    ) -> [Deck.Card.Identifier] {
        guard let at = sequence.firstIndex(of: card.id) else {
            return []
        }
        let before = sequence
        let position = { (id: Deck.Card.Identifier) in before.firstIndex(of: id) ?? -1 }
        let out = along(card, in: deck, direction: direction)
            .map(\.id)
            .filter { direction == .up ? position($0) > at : (0..<at).contains(position($0)) }
            .sorted { position($0) < position($1) }
        guard !out.isEmpty else {
            return []
        }
        sequence.removeAll { out.contains($0) }
        guard let moved = sequence.firstIndex(of: card.id) else {
            return out
        }
        sequence.insert(contentsOf: out, at: direction == .up ? moved : moved + 1)
        return out
    }

    /// Gives the cards the order of `sequence` with as few new ranks as
    /// possible: the longest run of cards whose ranks already increase in
    /// the new order keeps its ranks, and every other card gets one between
    /// its neighbours. The moved card always gets a new one.
    mutating func reorder(
        _ sequence: [Deck.Card.Identifier],
        moved: Deck.Card.Identifier,
        carried: [Deck.Card.Identifier]
    ) throws(Deck.Refusal) {
        var indices: [Deck.Card.Identifier: Int] = [:]
        for (index, card) in raw.cards.enumerated() {
            indices[card.id] = index
        }
        let ranks = sequence.compactMap { indices[$0].map { raw.cards[$0].rank } }
        guard ranks.count == sequence.count else {
            throw .unknownCard(moved)
        }
        let keep = Self.increasing(ranks, excluding: sequence.firstIndex(of: moved))

        var assigned: [Rank] = []
        for position in sequence.indices {
            if keep.contains(position) {
                assigned.append(ranks[position])
                continue
            }
            let upper = (position + 1..<sequence.count).first(where: keep.contains).map { ranks[$0] }
            do {
                assigned.append(try Rank.between(assigned.last, upper))
            } catch {
                throw .rank(error)
            }
        }

        let before = indices[moved].map { raw.cards[$0].rank }
        for (position, id) in sequence.enumerated() {
            if let index = indices[id] {
                raw.cards[index].rank = assigned[position]
            }
        }
        if let before, let index = indices[moved] {
            moves.append(Deck.Move(card: moved, from: before, to: raw.cards[index].rank, carried: carried, stamp: stamp))
        }
    }

    /// The positions of a longest strictly increasing run of `ranks`,
    /// leaving out `excluding`.
    static func increasing(
        _ ranks: [Rank],
        excluding: Int?
    ) -> Set<Int> {
        var length = Array(repeating: 0, count: ranks.count)
        var previous = Array(repeating: -1, count: ranks.count)
        var best = -1
        for i in ranks.indices where i != excluding {
            length[i] = 1
            for j in 0..<i where j != excluding && ranks[j] < ranks[i] && length[j] + 1 > length[i] {
                length[i] = length[j] + 1
                previous[i] = j
            }
            if best < 0 || length[i] > length[best] {
                best = i
            }
        }
        var keep: Set<Int> = []
        var i = best
        while i >= 0 {
            keep.insert(i)
            i = previous[i]
        }
        return keep
    }
}

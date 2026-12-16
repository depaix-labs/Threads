import Foundation
import Primitives

public extension Deck {
    /// Applies `changes` in order as `person` at `date`, all or nothing.
    /// Each change is checked against what it touches (the deck, a thread,
    /// a card or an item) on the deck as it stands before it. The result is
    /// checked as a whole deck, so a batch can pass through states that
    /// wouldn't stand alone (a side thread before its cards).
    func apply(
        _ changes: [Change],
        by person: Person,
        at date: Date
    ) throws(Refusal) -> Outcome {
        guard visibility(for: person) != nil else {
            throw .denied(person)
        }
        var editing = Editing(raw: raw, stamp: Stamp(at: date, by: person))
        for change in changes {
            try editing.apply(change)
        }
        editing.raw.version = raw.version + 1
        let next: Deck
        do {
            next = try Deck(editing.raw)
        } catch {
            throw .invalid(error)
        }
        return Outcome(deck: next, moves: editing.moves, writes: WriteSet(from: self, to: next, moves: editing.moves))
    }

    /// A new deck: its main thread, the owner alone, version 1.
    static func create(
        _ id: Identifier,
        title: Title,
        owner: Person,
        main: Thread.Identifier,
        thread: Title,
        hue: Hue = .brand,
        context: SourceKey? = nil
    ) throws(Deck.Error) -> Deck {
        try Deck(Raw(id: id, title: title, context: context, owner: owner, threads: [Thread(id: main, title: thread, hue: hue, role: .main)]))
    }
}

/// A batch on its way: the deck's raw data changing step by step.
struct Editing {
    var raw: Deck.Raw
    let stamp: Stamp
    var moves: [Deck.Move] = []

    var person: Person {
        stamp.by
    }

    typealias Node = Tree<Deck.Item>.Node

    mutating func apply(
        _ change: Deck.Change
    ) throws(Deck.Refusal) {
        try authorize(change)
        switch change {
        case .retitle(let title):
            raw.title = title

        case .addCard(let card, let thread, let title, let after):
            try addCard(card, thread: thread, title: title, after: after)
        case .retitleCard(let card, let title):
            try self.card(card) { $0.title = title }
        case .describeCard(let card, let summary):
            try self.card(card) { $0.summary = summary }
        case .scheduleCard(let card, let due):
            try self.card(card) { $0.due = due }
        case .closeCard(let card):
            let stamp = stamp
            try self.card(card) { $0.closed = $0.closed ?? stamp }
        case .reopenCard(let card):
            try self.card(card) { $0.closed = nil }
        case .removeCard(let card):
            try removeCard(card)
        case .moveCard(let card, let direction, let scope):
            try move(card, direction: direction, scope: scope)
        case .makeNext(let card, let scope):
            try makeNext(card, scope: scope)

        case .addSubject(let subject, let card, let title):
            try unused(subject.rawValue)
            try self.card(card) { $0.subjects.append(Deck.Subject(id: subject, title: title)) }
        case .retitleSubject(let subject, let title):
            let (c, s) = try locate(subject)
            raw.cards[c].subjects[s].title = title
        case .removeSubject(let subject):
            let (c, s) = try locate(subject)
            raw.cards[c].subjects.remove(at: s)

        case .addItem(let item, let subject, let parent, let title, let hint):
            try addItem(item, subject: subject, parent: parent, title: title, hint: hint)
        case .retitleItem(let item, let title):
            try self.item(item) { $0.value.title = title }
        case .hintItem(let item, let hint):
            try self.item(item) { $0.value.hint = hint }
        case .removeItem(let item):
            try removeItem(item)
        case .checkItem(let item):
            guard let node = node(item) else {
                throw .unknownItem(item)
            }
            guard node.children.isEmpty else {
                throw .parent(item)
            }
            let stamp = stamp
            try self.item(item) { $0.value.check = $0.value.check ?? stamp }
        case .uncheckItem(let item):
            try self.item(item) { $0.value.check = nil }
        case .assignItem(let item, let person):
            try self.item(item) { $0.value.assignee = person }

        case .addSide(let thread, let title, let hue, let branchesFrom, let mergesInto):
            try unused(thread.rawValue)
            let side = Deck.Thread.Side(branchesFrom: branchesFrom, mergesInto: mergesInto)
            raw.threads.append(Deck.Thread(id: thread, title: title, hue: hue, role: .side(side)))
        case .retitleThread(let thread, let title):
            let at = try index(of: thread)
            raw.threads[at].title = title
        case .recolorThread(let thread, let hue):
            let at = try index(of: thread)
            raw.threads[at].hue = hue
        case .mergeSide(let thread):
            try merge(thread)

        case .attach(let reference, let target):
            try attach(reference, to: target)
        case .detach(let reference, let target):
            try detach(reference, from: target)

        case .addMember(let person, let role):
            guard person != raw.owner, !raw.members.contains(where: { $0.person == person }) else {
                throw .memberTaken(person)
            }
            raw.members.append(Deck.Member(person: person, role: role))
        case .setRole(let person, let role):
            let at = try member(person)
            raw.members[at].role = role
        case .removeMember(let person):
            let at = try member(person)
            raw.members.remove(at: at)

        case .shareThread(let thread, let person, let role):
            try sharable(person)
            let at = try index(of: thread)
            Self.share(&raw.threads[at].shares, person, role)
        case .unshareThread(let thread, let person):
            let at = try index(of: thread)
            try Self.unshare(&raw.threads[at].shares, person)
        case .shareCard(let card, let person, let role):
            try sharable(person)
            let at = try index(of: card)
            Self.share(&raw.cards[at].shares, person, role)
        case .unshareCard(let card, let person):
            let at = try index(of: card)
            try Self.unshare(&raw.cards[at].shares, person)
        }
    }

    // MARK: access

    /// Whether `person` may make `change`, on the deck as it stands.
    /// Members and shares are the owner's; the order and the threads need a
    /// deck role; a card's content needs an editor's access to that card
    /// (deck, its thread, or the card itself); a check, also the item's
    /// assignee.
    func authorize(
        _ change: Deck.Change
    ) throws(Deck.Refusal) {
        switch change {
        case .addMember, .setRole, .removeMember, .shareThread, .unshareThread, .shareCard, .unshareCard:
            try owner()
        case .retitle, .removeCard, .moveCard, .makeNext, .addSide, .retitleThread, .recolorThread, .mergeSide:
            try edits(raw.access(for: person))
        case .addCard(_, let thread, _, _):
            _ = try index(of: thread)
            try edits(raw.access(for: person, to: thread))
        case .retitleCard(let card, _), .describeCard(let card, _), .scheduleCard(let card, _),
             .closeCard(let card), .reopenCard(let card), .addSubject(_, let card, _):
            try edits(card)
        case .retitleSubject(let subject, _), .removeSubject(let subject), .addItem(_, let subject, _, _, _):
            let (c, _) = try locate(subject)
            try edits(raw.cards[c].id)
        case .retitleItem(let item, _), .hintItem(let item, _), .removeItem(let item), .assignItem(let item, _):
            try edits(card(of: item))
        case .checkItem(let item), .uncheckItem(let item):
            _ = try card(of: item)
            guard let access = raw.access(for: person, to: item), access.edits || access == .assignee else {
                throw .denied(person)
            }
        case .attach(_, let target), .detach(_, let target):
            switch target {
            case .card(let card): try edits(card)
            case .item(let item): try edits(card(of: item))
            }
        }
    }

    func edits(
        _ card: Deck.Card.Identifier
    ) throws(Deck.Refusal) {
        _ = try index(of: card)
        try edits(raw.access(for: person, to: card))
    }

    func edits(
        _ access: Deck.Access?
    ) throws(Deck.Refusal) {
        guard access?.edits == true else {
            throw .denied(person)
        }
    }

    func card(
        of item: Deck.Item.Identifier
    ) throws(Deck.Refusal) -> Deck.Card.Identifier {
        guard let found = locate(item: item) else {
            throw .unknownItem(item)
        }
        return raw.cards[found.0].id
    }

    /// Shares go to people outside the owner.
    func sharable(
        _ person: Person
    ) throws(Deck.Refusal) {
        guard person != raw.owner else {
            throw .memberTaken(person)
        }
    }

    static func share(
        _ shares: inout [Deck.Share],
        _ person: Person,
        _ role: Deck.Member.Role
    ) {
        if let at = shares.firstIndex(where: { $0.person == person }) {
            shares[at].role = role
        } else {
            shares.append(Deck.Share(person: person, role: role))
        }
    }

    static func unshare(
        _ shares: inout [Deck.Share],
        _ person: Person
    ) throws(Deck.Refusal) {
        guard let at = shares.firstIndex(where: { $0.person == person }) else {
            throw .unknownShare(person)
        }
        shares.remove(at: at)
    }

    // MARK: cards

    mutating func addCard(
        _ id: Deck.Card.Identifier,
        thread: Deck.Thread.Identifier,
        title: Title,
        after: Deck.Card.Identifier?
    ) throws(Deck.Refusal) {
        try unused(id.rawValue)
        let threadIndex = try index(of: thread)
        let owner = raw.threads[threadIndex]
        let order = raw.cards.sorted { $0.rank < $1.rank }
        let lower: Rank?
        let upper: Rank?
        if let after {
            guard let anchor = order.first(where: { $0.id == after }) else {
                throw .unknownCard(after)
            }
            lower = anchor.rank
            upper = order.first { anchor.rank < $0.rank }?.rank
        } else if let last = order.last(where: { $0.thread == thread }) {
            // the end of its own thread
            lower = last.rank
            upper = order.first { last.rank < $0.rank }?.rank
        } else if let target = owner.side?.mergesInto.flatMap({ id in order.first { $0.id == id } }) {
            // a side thread's first card: just before the card it merges into
            lower = order.last { $0.rank < target.rank }?.rank
            upper = target.rank
        } else {
            lower = order.last?.rank
            upper = nil
        }
        let rank: Rank
        do {
            rank = try Rank.between(lower, upper)
        } catch {
            throw .rank(error)
        }
        raw.cards.append(Deck.Card(id: id, thread: thread, rank: rank, title: title))
    }

    mutating func removeCard(
        _ id: Deck.Card.Identifier
    ) throws(Deck.Refusal) {
        let at = try index(of: id)
        let anchored = raw.threads.contains { thread in
            thread.side?.branchesFrom == id || thread.side?.mergesInto == id
        }
        guard !anchored else {
            throw .anchored(id)
        }
        raw.cards.remove(at: at)
    }

    mutating func card(
        _ id: Deck.Card.Identifier,
        _ change: (inout Deck.Card) -> Void
    ) throws(Deck.Refusal) {
        let at = try index(of: id)
        change(&raw.cards[at])
    }

    // MARK: items

    mutating func addItem(
        _ id: Deck.Item.Identifier,
        subject: Deck.Subject.Identifier,
        parent: Deck.Item.Identifier?,
        title: Title,
        hint: Note?
    ) throws(Deck.Refusal) {
        try unused(id.rawValue)
        let (c, s) = try locate(subject)
        var tree = raw.cards[c].subjects[s].items.raw
        let node = Node(Deck.Item(id: id, title: title, hint: hint))
        if let parent {
            // a parent's state follows from its children: its own check goes
            let found = Self.update(&tree.roots, parent) { parent in
                parent.children.append(node)
                parent.value.check = nil
            }
            guard found else {
                throw .unknownItem(parent)
            }
        } else {
            tree.roots.append(node)
        }
        try store(tree, card: c, subject: s)
    }

    mutating func removeItem(
        _ id: Deck.Item.Identifier
    ) throws(Deck.Refusal) {
        guard let found = locate(item: id) else {
            throw .unknownItem(id)
        }
        let (c, s) = found
        var tree = raw.cards[c].subjects[s].items.raw
        _ = Self.remove(&tree.roots, id)
        try store(tree, card: c, subject: s)
    }

    mutating func item(
        _ id: Deck.Item.Identifier,
        _ change: (inout Node) -> Void
    ) throws(Deck.Refusal) {
        guard let found = locate(item: id) else {
            throw .unknownItem(id)
        }
        let (c, s) = found
        var tree = raw.cards[c].subjects[s].items.raw
        _ = Self.update(&tree.roots, id, change)
        try store(tree, card: c, subject: s)
    }

    func node(
        _ id: Deck.Item.Identifier
    ) -> Node? {
        guard let found = locate(item: id) else {
            return nil
        }
        let (c, s) = found
        return Self.find(raw.cards[c].subjects[s].items.raw.roots, id)
    }

    mutating func store(
        _ tree: Tree<Deck.Item>,
        card c: Int,
        subject s: Int
    ) throws(Deck.Refusal) {
        do {
            raw.cards[c].subjects[s].items = try Deck.Checklist(tree)
        } catch {
            throw .checklist(error)
        }
    }

    static func find(
        _ nodes: [Node],
        _ id: Deck.Item.Identifier
    ) -> Node? {
        for node in nodes {
            if node.value.id == id {
                return node
            }
            if let found = find(node.children, id) {
                return found
            }
        }
        return nil
    }

    static func update(
        _ nodes: inout [Node],
        _ id: Deck.Item.Identifier,
        _ change: (inout Node) -> Void
    ) -> Bool {
        for index in nodes.indices {
            if nodes[index].value.id == id {
                change(&nodes[index])
                return true
            }
            if update(&nodes[index].children, id, change) {
                return true
            }
        }
        return false
    }

    static func remove(
        _ nodes: inout [Node],
        _ id: Deck.Item.Identifier
    ) -> Bool {
        if let index = nodes.firstIndex(where: { $0.value.id == id }) {
            nodes.remove(at: index)
            return true
        }
        for index in nodes.indices where remove(&nodes[index].children, id) {
            return true
        }
        return false
    }

    // MARK: threads and references

    mutating func merge(
        _ id: Deck.Thread.Identifier
    ) throws(Deck.Refusal) {
        let at = try index(of: id)
        guard case .side(var side) = raw.threads[at].role else {
            throw .mainThread(id)
        }
        guard raw.cards.filter({ $0.thread == id }).allSatisfy(\.isDone) else {
            throw .open(id)
        }
        side.merged = side.merged ?? stamp
        raw.threads[at].role = .side(side)
    }

    mutating func attach(
        _ reference: Reference,
        to target: Deck.Target
    ) throws(Deck.Refusal) {
        switch target {
        case .card(let card):
            try self.card(card) { card in
                if !card.references.contains(reference) {
                    card.references.append(reference)
                }
            }
        case .item(let item):
            try self.item(item) { $0.value.reference = reference }
        }
    }

    mutating func detach(
        _ reference: Reference,
        from target: Deck.Target
    ) throws(Deck.Refusal) {
        switch target {
        case .card(let card):
            let at = try index(of: card)
            guard let position = raw.cards[at].references.firstIndex(of: reference) else {
                throw .unknownReference(reference)
            }
            raw.cards[at].references.remove(at: position)
        case .item(let item):
            guard node(item)?.value.reference == reference else {
                throw node(item) == nil ? .unknownItem(item) : .unknownReference(reference)
            }
            try self.item(item) { $0.value.reference = nil }
        }
    }

    // MARK: lookups

    func owner() throws(Deck.Refusal) {
        guard raw.access(for: person) == .owner else {
            throw .ownerOnly
        }
    }

    func index(
        of card: Deck.Card.Identifier
    ) throws(Deck.Refusal) -> Int {
        guard let index = raw.cards.firstIndex(where: { $0.id == card }) else {
            throw .unknownCard(card)
        }
        return index
    }

    func index(
        of thread: Deck.Thread.Identifier
    ) throws(Deck.Refusal) -> Int {
        guard let index = raw.threads.firstIndex(where: { $0.id == thread }) else {
            throw .unknownThread(thread)
        }
        return index
    }

    func member(
        _ person: Person
    ) throws(Deck.Refusal) -> Int {
        guard let index = raw.members.firstIndex(where: { $0.person == person }) else {
            throw .unknownMember(person)
        }
        return index
    }

    func locate(
        _ subject: Deck.Subject.Identifier
    ) throws(Deck.Refusal) -> (Int, Int) {
        for (c, card) in raw.cards.enumerated() {
            if let s = card.subjects.firstIndex(where: { $0.id == subject }) {
                return (c, s)
            }
        }
        throw .unknownSubject(subject)
    }

    func locate(
        item: Deck.Item.Identifier
    ) -> (Int, Int)? {
        for (c, card) in raw.cards.enumerated() {
            if let s = card.subjects.firstIndex(where: { $0.items.contains(item) }) {
                return (c, s)
            }
        }
        return nil
    }

    /// New things bring their own identifiers: none may be in use.
    func unused(
        _ id: UUID
    ) throws(Deck.Refusal) {
        let used = raw.threads.contains { $0.id.rawValue == id }
            || raw.cards.contains { card in
                card.id.rawValue == id || card.subjects.contains { subject in
                    subject.id.rawValue == id || subject.items.items.contains { $0.id.rawValue == id }
                }
            }
        guard !used else {
            throw .taken(id)
        }
    }

    /// The deck as it stands mid-batch, for what follows from it.
    func current() throws(Deck.Refusal) -> Deck {
        do {
            return try Deck(raw)
        } catch {
            throw .invalid(error)
        }
    }
}

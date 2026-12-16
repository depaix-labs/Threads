import Foundation
import Primitives
import TestFlows
import Threads

extension ThreadsFlows {
    static var validationFlow: TestFlow {
        TestFlow("deck-is-checked-as-a-whole", tags: ["deck", "validation"]) {
            Step("the sample deck is valid and in its one order") {
                let deck = try Fixture.deck()
                try Expect.equal(Fixture.names(deck), ["Plan", "Form", "Build", "Filing", "Launch"], "Rank order")
                try Expect.equal(deck.main.id, Fixture.main, "The main thread")
            }
            Step("exactly one main thread") {
                var raw = try Fixture.raw()
                raw.threads[1].role = .main
                try Expect.equal(Fixture.validation(raw), .mainThreads(2), "Two main threads")
                raw.threads = []
                raw.cards = []
                try Expect.equal(Fixture.validation(raw), .mainThreads(0), "None")
            }
            Step("an open side card may not rank below the card it merges into") {
                var raw = try Fixture.raw()
                raw.cards[3].rank = try Rank.between(raw.cards[4].rank, nil)
                try Expect.equal(Fixture.validation(raw), .mergeOrder(thread: Fixture.side, card: Fixture.filing), "Filing after Launch")
                raw.cards[3].closed = Stamp(at: Fixture.date, by: Fixture.owner)
                try Expect.equal(Fixture.validation(raw), nil, "Done side cards are history; they may sit anywhere")
            }
            Step("ranks and identifiers are used once, anchors are main cards") {
                var raw = try Fixture.raw()
                raw.cards[1].rank = raw.cards[0].rank
                try Expect.equal(Fixture.validation(raw), .duplicateRank(raw.cards[0].rank), "Same rank twice")
                raw = try Fixture.raw()
                raw.threads[1].role = .side(.init(branchesFrom: Fixture.form, mergesInto: Fixture.launch))
                try Expect.equal(Fixture.validation(raw), .anchor(thread: Fixture.side, card: Fixture.form), "Forks from a side card")
                raw = try Fixture.raw()
                raw.members.append(Deck.Member(person: Fixture.owner, role: .viewer))
                try Expect.equal(Fixture.validation(raw), .ownerListed, "The owner as a member")
            }
            Step("a deck decodes through its checks") {
                var raw = try Fixture.raw()
                let encoded = try JSONEncoder().encode(try Deck(raw))
                try Expect.equal(try JSONDecoder().decode(Deck.self, from: encoded), try Deck(raw), "Round trip")
                raw.cards[1].rank = raw.cards[0].rank
                let invalid = try JSONEncoder().encode(raw)
                try Expect.throwsError("An invalid deck doesn't decode") { _ = try JSONDecoder().decode(Deck.self, from: invalid) }
            }
        }
    }

    static var derivedFlow: TestFlow {
        TestFlow("status-blockers-urgency-focus", tags: ["deck", "derived"]) {
            Step("status per thread: the first open card is now") {
                let deck = try Fixture.deck()
                let status = { (id: Deck.Card.Identifier) in deck.card(id).map(deck.status) }
                try Expect.equal(status(Fixture.plan), .now, "Plan leads main")
                try Expect.equal(status(Fixture.build), .next, "Build waits")
                try Expect.equal(status(Fixture.form), .now, "Form leads the side thread")
            }
            Step("a side thread's open cards block the card it merges into") {
                let deck = try Fixture.deck()
                guard let launch = deck.card(Fixture.launch), let filing = deck.card(Fixture.filing) else {
                    throw Expect.missing("launch, filing")
                }
                try Expect.equal(deck.blockers(of: launch).map(\.id), [Fixture.form, Fixture.filing], "Both side cards, in order")
                try Expect.equal(deck.dependents(of: filing).map(\.id), [Fixture.launch], "Launch waits on filing")
            }
            Step("focus follows the main thread, and its blockers first") {
                var deck = try Fixture.deck()
                try Expect.equal(deck.focus?.card.id, Fixture.plan, "Plan first")
                deck = try Fixture.outcome(deck, [.closeCard(card: Fixture.plan), .closeCard(card: Fixture.build)]).deck
                try Expect.equal(deck.focus?.card.id, Fixture.form, "Launch is blocked: the side thread first")
                try Expect.equal(deck.focus?.item, nil, "Form has no items")
            }
            Step("the focus names the next unchecked item") {
                let deck = try Fixture.outcome(try Fixture.deck(), [.closeCard(card: Fixture.plan), .checkItem(item: Fixture.sketch)]).deck
                try Expect.equal(deck.focus?.card.id, Fixture.build, "Build is now")
                try Expect.equal(deck.focus?.item?.id, Fixture.frame, "Sketch is done; the first leaf of Parts is next")
            }
            Step("urgency: blocked, overdue, soon, calm, complete") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
                guard let today = calendar.date(from: DateComponents(year: 2027, month: 3, day: 10)) else {
                    throw Expect.missing("today")
                }
                let due = { (y: Int, m: Int, d: Int?) throws -> Deck.Change in
                    .scheduleCard(card: Fixture.build, due: try Due(d.map { try PartialDate(year: y, month: m, day: $0) } ?? PartialDate(year: y, month: m)))
                }
                let urgency = { (change: Deck.Change) throws -> Deck.Urgency in
                    let deck = try Fixture.outcome(try Fixture.deck(), [change]).deck
                    guard let card = deck.card(Fixture.build) else { throw Expect.missing("build") }
                    return deck.urgency(of: card, today: today, calendar: calendar)
                }
                try Expect.equal(try urgency(try due(2027, 3, 8)), .overdue(days: 2), "Two days late")
                try Expect.equal(try urgency(try due(2027, 3, 10)), .soon(days: 0), "Today")
                try Expect.equal(try urgency(try due(2027, 3, nil)), .calm, "March ends in three weeks")
                try Expect.equal(try urgency(try due(2027, 2, nil)), .overdue(days: 10), "February ended ten days ago")
                try Expect.equal(try urgency(.closeCard(card: Fixture.build)), .complete, "Closed")
                let deck = try Fixture.deck()
                guard let launch = deck.card(Fixture.launch) else { throw Expect.missing("launch") }
                try Expect.equal(deck.urgency(of: launch, today: today, calendar: calendar), .blocked([Fixture.side]), "Waiting on paperwork")
            }
        }
    }

    static var moveFlow: TestFlow {
        TestFlow("push-pull-carry", tags: ["deck", "order"]) {
            Step("a pull swaps with the open card before it and rewrites only the moved card") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.moveCard(card: Fixture.build, direction: .up, scope: .deck)])
                try Expect.equal(Fixture.names(outcome.deck), ["Plan", "Build", "Form", "Filing", "Launch"], "Build before Form")
                try Expect.equal(outcome.writes.cards.upserts.map(\.id), [Fixture.build], "One new rank")
                try Expect.equal(outcome.moves.map(\.card), [Fixture.build], "Logged")
                try Expect.equal(outcome.deck.version, 2, "Version moves on")
            }
            Step("in a thread's lane the other threads keep their places") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.moveCard(card: Fixture.plan, direction: .down, scope: .thread)])
                try Expect.equal(Fixture.names(outcome.deck), ["Build", "Form", "Plan", "Filing", "Launch"], "Plan and Build swap; Form stays third")
            }
            Step("a pull brings the card's blockers along") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.moveCard(card: Fixture.launch, direction: .up, scope: .thread)])
                try Expect.equal(Fixture.names(outcome.deck), ["Plan", "Form", "Filing", "Launch", "Build"], "Filing comes along before Launch")
                try Expect.equal(outcome.moves.first?.carried, [Fixture.filing], "Says what came along")
            }
            Step("make next puts the card first with what it waits on") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.makeNext(card: Fixture.launch, scope: .deck)])
                try Expect.equal(Fixture.names(outcome.deck), ["Form", "Filing", "Launch", "Plan", "Build"], "Paperwork, then Launch")
                try Expect.equal(Fixture.refusal(outcome.deck, [.makeNext(card: Fixture.form, scope: .deck)]), .alreadyNext(Fixture.form), "Form is already first")
            }
            Step("a push steps past what waits on it and stops at the end") {
                try Expect.equal(Fixture.refusal(try Fixture.deck(), [.moveCard(card: Fixture.filing, direction: .down, scope: .deck)]), .edge(Fixture.filing), "Only Launch is after, and it waits on Filing")
                try Expect.equal(Fixture.refusal(try Fixture.deck(), [.moveCard(card: Fixture.plan, direction: .up, scope: .deck)]), .edge(Fixture.plan), "Plan is first")
            }
            Step("done cards stay where they are") {
                let deck = try Fixture.outcome(try Fixture.deck(), [.closeCard(card: Fixture.plan)]).deck
                try Expect.equal(Fixture.refusal(deck, [.moveCard(card: Fixture.plan, direction: .down, scope: .deck)]), .finished(Fixture.plan), "History")
                try Expect.equal(Fixture.refusal(deck, [.moveCard(card: Fixture.build, direction: .up, scope: .thread)]), .edge(Fixture.build), "Done Plan isn't stepped past")
            }
            Step("a new card goes to the end of its thread, a side's first card before its merge") {
                let card = Deck.Card.Identifier(rawValue: Fixture.uuid(60))
                var deck = try Fixture.outcome(try Fixture.deck(), [.addCard(card: card, thread: Fixture.main, title: try Fixture.title("Review"), after: nil)]).deck
                try Expect.equal(Fixture.names(deck).last, "Review", "After Launch")
                let side = Deck.Thread.Identifier(rawValue: Fixture.uuid(22))
                let first = Deck.Card.Identifier(rawValue: Fixture.uuid(61))
                deck = try Fixture.outcome(deck, [
                    .addSide(thread: side, title: try Fixture.title("Hiring"), hue: .info, branchesFrom: nil, mergesInto: Fixture.build),
                    .addCard(card: first, thread: side, title: try Fixture.title("Post"), after: nil),
                ]).deck
                try Expect.equal(Fixture.names(deck), ["Plan", "Form", "Post", "Build", "Filing", "Launch", "Review"], "Just before Build")
            }
        }
    }

    static var itemFlow: TestFlow {
        TestFlow("checklists", tags: ["deck", "items"]) {
            Step("only leaves are checked") {
                try Expect.equal(Fixture.refusal(try Fixture.deck(), [.checkItem(item: Fixture.parts)]), .parent(Fixture.parts), "Parts has children")
            }
            Step("every leaf checked completes the card") {
                let deck = try Fixture.outcome(try Fixture.deck(), [
                    .checkItem(item: Fixture.sketch),
                    .checkItem(item: Fixture.frame),
                    .checkItem(item: Fixture.wheels),
                ]).deck
                guard let build = deck.card(Fixture.build) else { throw Expect.missing("build") }
                try Expect.true(build.isComplete, "All leaves checked")
                try Expect.equal(deck.status(of: build), .done, "Done")
                try Expect.equal(build.leaves.compactMap(\.check?.by), [Fixture.owner, Fixture.owner, Fixture.owner], "Who checked them")
            }
            Step("a child under a checked item takes its check away") {
                let child = Deck.Item.Identifier(rawValue: Fixture.uuid(70))
                let deck = try Fixture.outcome(try Fixture.deck(), [
                    .checkItem(item: Fixture.sketch),
                    .addItem(item: child, subject: Fixture.tasks, parent: Fixture.sketch, title: try Fixture.title("Detail"), hint: nil),
                ]).deck
                guard let build = deck.card(Fixture.build) else { throw Expect.missing("build") }
                let sketch = build.subjects[0].items.items.first { $0.id == Fixture.sketch }
                try Expect.equal(sketch?.check, nil, "Its state now follows from Detail")
                try Expect.equal(build.nextItem?.id, child, "Detail is next")
            }
            Step("nesting stops at three levels") {
                let id = { (n: Int) in Deck.Item.Identifier(rawValue: Fixture.uuid(80 + n)) }
                let refusal = Fixture.refusal(try Fixture.deck(), [
                    .addItem(item: id(1), subject: Fixture.tasks, parent: Fixture.frame, title: try Fixture.title("Bolt"), hint: nil),
                    .addItem(item: id(2), subject: Fixture.tasks, parent: id(1), title: try Fixture.title("Thread"), hint: nil),
                ])
                try Expect.equal(refusal, .checklist(.deep(id(2))), "A fourth level")
            }
            Step("removing a parent removes its children") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.removeItem(item: Fixture.parts)])
                try Expect.equal(Set(outcome.writes.items.deletes), [Fixture.parts, Fixture.frame, Fixture.wheels], "Three rows go")
            }
        }
    }

    static var accessFlow: TestFlow {
        TestFlow("who-may-change-what", tags: ["deck", "access"]) {
            Step("viewers and strangers change nothing") {
                let deck = try Fixture.deck()
                try Expect.equal(deck.access(for: Fixture.viewer), .viewer, "A viewer")
                try Expect.equal(deck.access(for: Fixture.stranger), nil, "Not theirs")
                try Expect.equal(Fixture.refusal(deck, [.closeCard(card: Fixture.plan)], by: Fixture.viewer), .denied(Fixture.viewer), "Viewer")
                try Expect.equal(Fixture.refusal(deck, [.closeCard(card: Fixture.plan)], by: Fixture.stranger), .denied(Fixture.stranger), "Stranger")
            }
            Step("editors change cards, only the owner manages members") {
                let deck = try Fixture.deck()
                try Expect.doesNotThrow("An editor closes a card") { _ = try Fixture.outcome(deck, [.closeCard(card: Fixture.plan)], by: Fixture.editor) }
                try Expect.equal(Fixture.refusal(deck, [.setRole(person: Fixture.viewer, role: .editor)], by: Fixture.editor), .ownerOnly, "Editor")
                let outcome = try Fixture.outcome(deck, [.setRole(person: Fixture.viewer, role: .editor), .addMember(person: Fixture.stranger, role: .viewer)])
                try Expect.equal(outcome.deck.access(for: Fixture.viewer), .editor, "Promoted")
                try Expect.equal(outcome.deck.access(for: Fixture.stranger), .viewer, "Added")
                try Expect.equal(Fixture.refusal(deck, [.addMember(person: Fixture.owner, role: .viewer)]), .memberTaken(Fixture.owner), "The owner as a member")
            }
            Step("a batch applies whole or not at all") {
                let deck = try Fixture.deck()
                let refusal = Fixture.refusal(deck, [.closeCard(card: Fixture.plan), .checkItem(item: Fixture.parts)])
                try Expect.equal(refusal, .parent(Fixture.parts), "The second change fails")
                try Expect.equal(deck.card(Fixture.plan)?.closed, nil, "The first didn't happen")
                try Expect.equal(deck.version, 1, "Same version")
            }
            Step("a side thread merges once its cards are done, and the deck checks it") {
                let deck = try Fixture.deck()
                try Expect.equal(Fixture.refusal(deck, [.mergeSide(thread: Fixture.side)]), .open(Fixture.side), "Form and Filing are open")
                try Expect.equal(Fixture.refusal(deck, [.mergeSide(thread: Fixture.main)]), .mainThread(Fixture.main), "Main doesn't merge")
                let merged = try Fixture.outcome(deck, [.closeCard(card: Fixture.form), .closeCard(card: Fixture.filing), .mergeSide(thread: Fixture.side)]).deck
                try Expect.notNil(merged.thread(Fixture.side)?.side?.merged, "Stamped")
                try Expect.equal(Fixture.refusal(merged, [.reopenCard(card: Fixture.form)]), .invalid(.mergedOpen(thread: Fixture.side, card: Fixture.form)), "A merged thread stays done")
                try Expect.equal(Fixture.refusal(deck, [.removeCard(card: Fixture.launch)]), .anchored(Fixture.launch), "Paperwork merges into Launch")
            }
        }
    }

    static var writeFlow: TestFlow {
        TestFlow("write-sets", tags: ["deck", "writes"]) {
            Step("a new deck writes every row") {
                let deck = try Fixture.deck()
                let writes = Deck.WriteSet(from: nil, to: deck)
                try Expect.equal(writes.cards.upserts.count, 5, "Five cards")
                try Expect.equal(writes.items.upserts.map(\.id), [Fixture.sketch, Fixture.parts, Fixture.frame, Fixture.wheels], "Items depth first")
                try Expect.equal(writes.items.upserts.map(\.parent), [nil, nil, Fixture.parts, Fixture.parts], "With their parents")
                try Expect.equal(writes.items.upserts.map(\.position), [0, 1, 0, 1], "And positions among siblings")
                try Expect.equal(writes.members.upserts.count, 2, "Two members")
                try Expect.true(writes.cards.deletes.isEmpty, "Nothing to delete")
            }
            Step("a change writes only what changed") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [.checkItem(item: Fixture.frame), .retitle(title: try Fixture.title("Workshop 2"))])
                try Expect.equal(outcome.writes.items.upserts.map(\.id), [Fixture.frame], "One item")
                try Expect.true(outcome.writes.cards.isEmpty, "No card rows")
                try Expect.equal(outcome.writes.deck.title.raw, "Workshop 2", "The deck row")
                try Expect.equal(outcome.writes.deck.version, 2, "With its new version")
            }
            Step("references are a set per card") {
                let reference = try Reference(.init(source: "crm.client", key: "c-17"))
                let attached = try Fixture.outcome(try Fixture.deck(), [.attach(reference: reference, to: .card(Fixture.build)), .attach(reference: reference, to: .card(Fixture.build))])
                try Expect.equal(attached.writes.references.upserts.count, 1, "Attached once")
                let detached = try Fixture.outcome(attached.deck, [.detach(reference: reference, from: .card(Fixture.build))])
                try Expect.equal(detached.writes.references.deletes.map(\.card), [Fixture.build], "Gone")
                try Expect.equal(Fixture.refusal(detached.deck, [.detach(reference: reference, from: .card(Fixture.build))]), .unknownReference(reference), "Not there")
            }
            Step("new identifiers must be new") {
                try Expect.equal(
                    Fixture.refusal(try Fixture.deck(), [.addCard(card: Fixture.plan, thread: Fixture.main, title: try Fixture.title("Again"), after: nil)]),
                    .taken(Fixture.plan.rawValue),
                    "Plan's identifier"
                )
            }
        }
    }

    static var errorFlow: TestFlow {
        TestFlow("errors-explain-themselves", tags: ["errors"]) {
            Step("a refusal has a code, a reason and a disposition") {
                guard let refusal = Fixture.refusal(try Fixture.deck(), [.moveCard(card: Fixture.plan, direction: .up, scope: .deck)]) else {
                    throw Expect.missing("refusal")
                }
                try Expect.equal(refusal.errorIdentity.namespace, "threads.change", "Namespace")
                try Expect.equal(refusal.errorCode, "edge", "Code")
                try Expect.equal(refusal.errorDisposition, .invalid_input, "Change the request")
                try Expect.true(refusal.errorPresentation.reason?.contains("no open card") == true, "Says why")
                try Expect.equal(Deck.Refusal.denied(Fixture.viewer).errorDisposition, .requires_access, "Ask for access")
            }
            Step("a nested error keeps its own code") {
                try Expect.equal(Deck.Refusal.invalid(.mergeOrder(thread: Fixture.side, card: Fixture.form)).errorCode, "invalid_merge_order", "Prefixed")
                try Expect.equal(Rank.Error.zero.errorCode, "trailing_zero", "Rank")
            }
        }
    }
}

extension Expect {
    /// A value the step needs wasn't there.
    static func missing(
        _ what: String
    ) -> TestFlowAssertionFailure {
        TestFlowAssertionFailure(label: what, message: "missing", actual: "nil", expected: what)
    }
}

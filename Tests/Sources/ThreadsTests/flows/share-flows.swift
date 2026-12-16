import Foundation
import TestFlows
import Threads

extension ThreadsFlows {
    static var shareFlow: TestFlow {
        TestFlow("shares-and-assignees", tags: ["deck", "access", "shares"]) {
            Step("a shared card is all they see, and all they edit") {
                let deck = try Fixture.outcome(try Fixture.deck(), [.shareCard(card: Fixture.build, person: Fixture.stranger, role: .editor)]).deck
                try Expect.equal(deck.visibility(for: Fixture.stranger), .shared(cards: [Fixture.build], items: []), "Only Build")
                try Expect.equal(deck.access(for: Fixture.stranger, to: Fixture.build), .editor, "Edits Build")
                try Expect.equal(deck.access(for: Fixture.stranger, to: Fixture.plan), nil, "Not Plan")
                try Expect.doesNotThrow("Checks an item on Build") { _ = try Fixture.outcome(deck, [.checkItem(item: Fixture.frame)], by: Fixture.stranger) }
                try Expect.doesNotThrow("Edits Build") { _ = try Fixture.outcome(deck, [.retitleCard(card: Fixture.build, title: try Fixture.title("Build it"))], by: Fixture.stranger) }
                try Expect.equal(Fixture.refusal(deck, [.closeCard(card: Fixture.plan)], by: Fixture.stranger), .denied(Fixture.stranger), "Plan isn't shared")
                try Expect.equal(Fixture.refusal(deck, [.moveCard(card: Fixture.build, direction: .up, scope: .deck)], by: Fixture.stranger), .denied(Fixture.stranger), "The order is the deck's")
            }
            Step("a shared thread covers its cards, and new ones on it") {
                let viewing = try Fixture.outcome(try Fixture.deck(), [.shareThread(thread: Fixture.side, person: Fixture.stranger, role: .viewer)]).deck
                try Expect.equal(viewing.visibility(for: Fixture.stranger), .shared(cards: [Fixture.form, Fixture.filing], items: []), "Paperwork's cards")
                try Expect.equal(Fixture.refusal(viewing, [.closeCard(card: Fixture.form)], by: Fixture.stranger), .denied(Fixture.stranger), "A viewer reads")

                let editing = try Fixture.outcome(viewing, [.shareThread(thread: Fixture.side, person: Fixture.stranger, role: .editor)]).deck
                try Expect.equal(editing.thread(Fixture.side)?.shares.count, 1, "Sharing again changes the role")
                let card = Deck.Card.Identifier(rawValue: Fixture.uuid(62))
                let added = try Fixture.outcome(editing, [.addCard(card: card, thread: Fixture.side, title: try Fixture.title("Receipt"), after: nil)], by: Fixture.stranger)
                try Expect.equal(added.deck.access(for: Fixture.stranger, to: card), .editor, "The new card is theirs too")
                let other = Deck.Card.Identifier(rawValue: Fixture.uuid(63))
                try Expect.equal(
                    Fixture.refusal(editing, [.addCard(card: other, thread: Fixture.main, title: try Fixture.title("Elsewhere"), after: nil)], by: Fixture.stranger),
                    .denied(Fixture.stranger),
                    "Not on the main thread"
                )
            }
            Step("an assignee checks their item and nothing else") {
                let deck = try Fixture.outcome(try Fixture.deck(), [.assignItem(item: Fixture.wheels, person: Fixture.stranger)]).deck
                try Expect.equal(deck.visibility(for: Fixture.stranger), .shared(cards: [], items: [Fixture.wheels]), "Their item")
                try Expect.equal(deck.access(for: Fixture.stranger, to: Fixture.wheels), .assignee, "Assignee")
                let checked = try Fixture.outcome(deck, [.checkItem(item: Fixture.wheels)], by: Fixture.stranger).deck
                try Expect.equal(checked.card(Fixture.build)?.leaves.first { $0.id == Fixture.wheels }?.check?.by, Fixture.stranger, "Checked by them")
                try Expect.equal(Fixture.refusal(deck, [.checkItem(item: Fixture.frame)], by: Fixture.stranger), .denied(Fixture.stranger), "Not Frame")
                try Expect.equal(Fixture.refusal(deck, [.retitleItem(item: Fixture.wheels, title: try Fixture.title("Tyres"))], by: Fixture.stranger), .denied(Fixture.stranger), "Checking, not editing")
                try Expect.equal(Fixture.refusal(deck, [.checkItem(item: Fixture.wheels)], by: Fixture.viewer), .denied(Fixture.viewer), "A deck viewer doesn't check")
            }
            Step("only the owner shares, never with themselves") {
                let deck = try Fixture.deck()
                try Expect.equal(Fixture.refusal(deck, [.shareCard(card: Fixture.plan, person: Fixture.stranger, role: .viewer)], by: Fixture.editor), .ownerOnly, "An editor")
                try Expect.equal(Fixture.refusal(deck, [.shareCard(card: Fixture.plan, person: Fixture.owner, role: .viewer)]), .memberTaken(Fixture.owner), "The owner")
                try Expect.equal(Fixture.refusal(deck, [.unshareCard(card: Fixture.plan, person: Fixture.stranger)]), .unknownShare(Fixture.stranger), "Nothing to unshare")
                var raw = try Fixture.raw()
                raw.cards[0].shares = [Deck.Share(person: Fixture.stranger, role: .viewer), Deck.Share(person: Fixture.stranger, role: .editor)]
                try Expect.equal(Fixture.validation(raw), .duplicateMember(Fixture.stranger), "Twice on one card")
            }
            Step("shares and assignees are rows to store") {
                let outcome = try Fixture.outcome(try Fixture.deck(), [
                    .shareCard(card: Fixture.build, person: Fixture.stranger, role: .editor),
                    .shareThread(thread: Fixture.side, person: Fixture.editor, role: .viewer),
                    .assignItem(item: Fixture.frame, person: Fixture.editor),
                ])
                try Expect.equal(outcome.writes.cardShares.upserts.map(\.person), [Fixture.stranger], "Card share")
                try Expect.equal(outcome.writes.threadShares.upserts.map(\.target), [Fixture.side], "Thread share")
                try Expect.equal(outcome.writes.items.upserts.map(\.assignee), [Fixture.editor], "Assignee")
                let unshared = try Fixture.outcome(outcome.deck, [.unshareCard(card: Fixture.build, person: Fixture.stranger)])
                try Expect.equal(unshared.writes.cardShares.deletes.map(\.person), [Fixture.stranger], "Gone")
            }
        }
    }
}

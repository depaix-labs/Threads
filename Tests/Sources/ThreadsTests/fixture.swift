import Foundation
import Primitives
import Threads

/// A sample deck with placeholder names: a main thread (plan, build,
/// launch) and one side thread (paperwork) that forks from plan and merges
/// into launch, its two cards between them.
///
///     order:  plan  form  build  filing  launch
///     thread: main  side  main   side    main
enum Fixture {
    static func uuid(
        _ n: Int
    ) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-7000-8000-%012d", n)) ?? UUID()
    }

    static let owner = Person(rawValue: uuid(1))
    static let editor = Person(rawValue: uuid(2))
    static let viewer = Person(rawValue: uuid(3))
    static let stranger = Person(rawValue: uuid(4))

    static let deckID = Deck.Identifier(rawValue: uuid(10))
    static let main = Deck.Thread.Identifier(rawValue: uuid(20))
    static let side = Deck.Thread.Identifier(rawValue: uuid(21))

    static let plan = Deck.Card.Identifier(rawValue: uuid(30))
    static let form = Deck.Card.Identifier(rawValue: uuid(31))
    static let build = Deck.Card.Identifier(rawValue: uuid(32))
    static let filing = Deck.Card.Identifier(rawValue: uuid(33))
    static let launch = Deck.Card.Identifier(rawValue: uuid(34))

    static let tasks = Deck.Subject.Identifier(rawValue: uuid(40))
    static let sketch = Deck.Item.Identifier(rawValue: uuid(50))
    static let parts = Deck.Item.Identifier(rawValue: uuid(51))
    static let frame = Deck.Item.Identifier(rawValue: uuid(52))
    static let wheels = Deck.Item.Identifier(rawValue: uuid(53))

    static let date = Date(timeIntervalSince1970: 1_800_000_000)

    static func title(
        _ text: String
    ) throws -> Title {
        try Title(text)
    }

    static func raw() throws -> Deck.Raw {
        let ranks = Rank.sequence(5)
        let checklist = try Deck.Checklist(Tree(roots: [
            .init(Deck.Item(id: sketch, title: try title("Sketch"))),
            .init(Deck.Item(id: parts, title: try title("Parts")), children: [
                .init(Deck.Item(id: frame, title: try title("Frame"))),
                .init(Deck.Item(id: wheels, title: try title("Wheels"))),
            ]),
        ]))
        return Deck.Raw(
            id: deckID,
            title: try title("Workshop"),
            owner: owner,
            members: [
                Deck.Member(person: editor, role: .editor),
                Deck.Member(person: viewer, role: .viewer),
            ],
            threads: [
                Deck.Thread(id: main, title: try title("Main"), hue: .brand, role: .main),
                Deck.Thread(id: side, title: try title("Paperwork"), hue: .accent, role: .side(.init(branchesFrom: plan, mergesInto: launch))),
            ],
            cards: [
                Deck.Card(id: plan, thread: main, rank: ranks[0], title: try title("Plan")),
                Deck.Card(id: form, thread: side, rank: ranks[1], title: try title("Form")),
                Deck.Card(id: build, thread: main, rank: ranks[2], title: try title("Build"), subjects: [
                    Deck.Subject(id: tasks, title: try title("Tasks"), items: checklist),
                ]),
                Deck.Card(id: filing, thread: side, rank: ranks[3], title: try title("Filing")),
                Deck.Card(id: launch, thread: main, rank: ranks[4], title: try title("Launch")),
            ]
        )
    }

    static func deck() throws -> Deck {
        try Deck(try raw())
    }

    /// The deck after `changes` by `person`, or the refusal.
    static func apply(
        _ deck: Deck,
        _ changes: [Deck.Change],
        by person: Person = owner
    ) -> Result<Deck.Outcome, Deck.Refusal> {
        do {
            return .success(try deck.apply(changes, by: person, at: date))
        } catch {
            return .failure(error)
        }
    }

    static func outcome(
        _ deck: Deck,
        _ changes: [Deck.Change],
        by person: Person = owner
    ) throws -> Deck.Outcome {
        try deck.apply(changes, by: person, at: date)
    }

    static func refusal(
        _ deck: Deck,
        _ changes: [Deck.Change],
        by person: Person = owner
    ) -> Deck.Refusal? {
        if case .failure(let refusal) = apply(deck, changes, by: person) {
            return refusal
        }
        return nil
    }

    static func names(
        _ deck: Deck
    ) -> [String] {
        deck.cards.map(\.title.raw)
    }

    static func validation(
        _ raw: Deck.Raw
    ) -> Deck.Error? {
        do {
            _ = try Deck(raw)
            return nil
        } catch {
            return error
        }
    }
}

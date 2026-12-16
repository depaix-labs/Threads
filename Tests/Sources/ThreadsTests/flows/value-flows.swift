import Foundation
import Primitives
import TestFlows
import Threads

extension ThreadsFlows {
    static var rankFlow: TestFlow {
        TestFlow("rank-between-and-sequence", tags: ["rank"]) {
            Step("the first rank is the middle digit") {
                try Expect.equal(try Rank.between(nil, nil).raw, "V", "Middle of 0-9A-Za-z")
            }
            Step("between is strictly between, also when one gap is split again and again") {
                let low = try Rank("A")
                var high = try Rank("B")
                for _ in 0..<200 {
                    let middle = try Rank.between(low, high)
                    try Expect.true(low < middle && middle < high, "\(middle) lies between \(low) and \(high)")
                    try Expect.false(middle.raw.hasSuffix("0"), "\(middle) doesn't end in 0")
                    high = middle
                }
                try Expect.true(high.raw.count < 64, "Keys stay short: \(high.raw.count) digits after 200 splits")
            }
            Step("between a rank and the end, and the start and a rank") {
                let rank = try Rank("z")
                let after = try Rank.between(rank, nil)
                try Expect.true(rank < after, "\(after) comes after z")
                let first = try Rank("1")
                let before = try Rank.between(nil, first)
                try Expect.true(before < first, "\(before) comes before 1")
            }
            Step("a sequence is increasing") {
                let ranks = Rank.sequence(50)
                try Expect.equal(ranks, ranks.sorted(), "Already in order")
                try Expect.equal(Set(ranks).count, 50, "All different")
            }
            Step("malformed ranks and a reversed pair are refused") {
                for bad in ["", "V0", "a-b", "é"] {
                    try Expect.throwsError("\(bad) is not a rank") { _ = try Rank(bad) }
                }
                try Expect.throwsError("No rank between b and a") { _ = try Rank.between(try Rank("b"), try Rank("a")) }
                try Expect.throwsError("No rank between a and a") { _ = try Rank.between(try Rank("a"), try Rank("a")) }
            }
            Step("byte order is digit order") {
                try Expect.true(try Rank("9") < (try Rank("A")), "Digits before capitals")
                try Expect.true(try Rank("Z") < (try Rank("a")), "Capitals before lowercase")
                try Expect.true(try Rank("V") < (try Rank("V1")), "A longer key after its prefix")
            }
        }
    }

    static var valueFlow: TestFlow {
        TestFlow("values-parse-at-the-edge", tags: ["values"]) {
            Step("a title is trimmed, never blank or too long") {
                try Expect.equal(try Title("  Plan  ").raw, "Plan", "Trimmed")
                try Expect.throwsError("Blank") { _ = try Title("   ") }
                try Expect.throwsError("Too long") { _ = try Title(String(repeating: "x", count: 121)) }
            }
            Step("a card is due on a day or in a month, not just a year") {
                try Expect.equal(try Due(try PartialDate(year: 2027, month: 1)).precision, .month, "A month")
                try Expect.equal(try Due(try PartialDate(year: 2027, month: 1, day: 12)).precision, .day, "A day")
                try Expect.throwsError("Only a year") { _ = try Due(PartialDate(year: 2027)) }
                try Expect.throwsError("Nothing") { _ = try Due(PartialDate()) }
            }
            Step("a month ends on its last day") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
                let end = try Due(try PartialDate(year: 2028, month: 2)).end(in: calendar)
                try Expect.equal(end.map { calendar.component(.day, from: $0) }, 29, "February 2028 has 29 days")
            }
            Step("a source is lowercase words joined by dots") {
                try Expect.equal(try SourceKey("crm.client").raw, "crm.client", "Accepted")
                for bad in ["crm", "Crm.client", "crm..client", "crm.client-1", ""] {
                    try Expect.throwsError("\(bad) is not a source") { _ = try SourceKey(bad) }
                }
                let reference = try Reference(.init(source: "crm.client", key: "  c-17 "))
                try Expect.equal(reference.key, "c-17", "The key is trimmed")
            }
            Step("a checklist holds three levels, checks only on leaves") {
                let id = { (n: Int) in Deck.Item.Identifier(rawValue: Fixture.uuid(900 + n)) }
                let item = { (n: Int) throws -> Deck.Item in Deck.Item(id: id(n), title: try Title("Item \(n)")) }
                let three = Tree(roots: [.init(try item(1), children: [.init(try item(2), children: [.init(try item(3))])])])
                try Expect.doesNotThrow("Three levels") { _ = try Deck.Checklist(three) }
                let four = Tree(roots: [.init(try item(1), children: [.init(try item(2), children: [.init(try item(3), children: [.init(try item(4))])])])])
                try Expect.throwsError("Four levels") { _ = try Deck.Checklist(four) }
                var checked = try item(1)
                checked.check = Stamp(at: Fixture.date, by: Fixture.owner)
                try Expect.throwsError("A checked parent") { _ = try Deck.Checklist(Tree(roots: [.init(checked, children: [.init(try item(2))])])) }
            }
        }
    }
}

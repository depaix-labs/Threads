import Foundation

public extension Deck {
    /// What a card's ring says, in order of precedence.
    enum Urgency: Sendable, Hashable {
        case complete
        /// Side threads that still have to merge into it.
        case blocked([Thread.Identifier])
        /// Days past its due day (at least 1).
        case overdue(days: Int)
        /// Due today (0) or within a week.
        case soon(days: Int)
        /// Due later than a week out, or not due at all.
        case calm
    }

    /// How many days before the due day `soon` starts.
    static let soonWithin = 7

    func urgency(
        of card: Card,
        today: Date,
        calendar: Calendar
    ) -> Urgency {
        if card.isDone {
            return .complete
        }
        let blocking = blockingThreads(of: card)
        if !blocking.isEmpty {
            return .blocked(blocking.map(\.id))
        }
        guard
            let end = card.due?.end(in: calendar),
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: end)).day
        else {
            return .calm
        }
        if days < 0 {
            return .overdue(days: -days)
        }
        if days <= Self.soonWithin {
            return .soon(days: days)
        }
        return .calm
    }
}

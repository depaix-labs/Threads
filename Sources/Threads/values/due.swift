import Foundation
import Primitives

/// When a card is due: a day ("12 Dec") or a whole month ("January"), so a
/// plan made by the month needs no made-up day.
public struct Due: CodableInvariant, Sendable, Hashable {
    public let raw: PartialDate

    public init(_ raw: PartialDate) throws(Due.Error) {
        guard let precision = raw.precision, precision != .year else {
            throw .imprecise
        }
        self.raw = raw
    }

    public var precision: DatePrecision {
        raw.day == nil ? .month : .day
    }

    /// The last day it covers, at its start: the day itself, or a month's
    /// last day. Urgency counts to here.
    public func end(
        in calendar: Calendar
    ) -> Date? {
        guard let year = raw.year, let month = raw.month else {
            return nil
        }
        if let day = raw.day {
            return calendar.date(from: DateComponents(year: year, month: month, day: day))
        }
        guard
            let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
            let days = calendar.range(of: .day, in: .month, for: first)
        else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: days.count))
    }

    public enum Error: Swift.Error, Sendable, Hashable {
        /// Only a year, or nothing: a card is due on a day or in a month.
        case imprecise
    }
}

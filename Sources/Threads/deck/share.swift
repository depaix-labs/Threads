public extension Deck {
    /// Part of a deck shared with someone outside its members: a thread
    /// (all its cards) or one card. They see only what is shared, the card
    /// itself, not its place among the rest.
    ///
    /// An editor share lets them edit the shared cards and their
    /// checklists (and add cards to a shared thread). The order stays the
    /// deck's: moves, merges and anything outside the share need a deck
    /// role. Only the owner shares.
    struct Share: Sendable, Codable, Hashable {
        public let person: Person
        public var role: Member.Role

        public init(person: Person, role: Member.Role) {
            self.person = person
            self.role = role
        }
    }
}

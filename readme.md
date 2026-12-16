# Threads

A focused task deck as a Swift library: one card at a time, side threads that merge back.

- **Deck**: one main thread and the side threads beside it, their cards in one order across the deck. A `Deck` is checked as a whole when it is made or decoded: one main thread, unique identifiers and ranks, side threads anchored on main cards, and every open side card before the card it merges into.
- **Cards**: subjects with checklists (`Tree` of items, three levels, checks only on leaves), a due day or month, references to records elsewhere.
- **Changes**: every write is a `Deck.Change` (add, edit, move, check, merge, members). `deck.apply(changes, by:at:)` applies a batch whole or not at all. It answers the new deck, the moves it made, and a `WriteSet` of the rows to store.
- **Order**: `Rank` is a fractional index key (base 62, byte order = order), so a move rewrites only the moved card. Pushes and pulls carry what the merges require: a pull brings the card's blockers, a push what waits on it.
- **Derived, never stored**: status (now, next, done), blockers, urgency, and the focus (the card to work on and its next item).

Who may change what is the deck's: the owner manages members, editors change cards, viewers read. A `Person` is opaque; whoever uses the library decides what it identifies.

Tests: `sbm test` (TestFlows, `t_threads`).

# Threads

A focused task deck as a Swift library: one card at a time, side threads that merge back.

- **Deck**: one main thread and the side threads beside it, their cards in one order across the deck. A `Deck` is checked as a whole when it is made or decoded: one main thread, unique identifiers and ranks, side threads anchored on main cards, and every open side card before the card it merges into.
- **Cards**: subjects with checklists (`Tree` of items, three levels, checks only on leaves), a due day or month, references to records elsewhere.
- **Changes**: every write is a `Deck.Change` (add, edit, move, check, merge, members). `deck.apply(changes, by:at:)` applies a batch whole or not at all. It answers the new deck, the moves it made, and a `WriteSet` of the rows to store.
- **Order**: `Rank` is a fractional index key (base 62, byte order = order), so a move rewrites only the moved card. Pushes and pulls carry what the merges require: a pull brings the card's blockers, a push what waits on it.
- **Derived, never stored**: status (now, next, done), blockers, urgency, and the focus (the card to work on and its next item).

Who may change what:
- **Members** (owner, editors, viewers) see the whole deck. The owner alone manages members and shares; editors change everything else; viewers read.
- **Shares** give someone outside the members one thread (its cards, and new cards on it) or one card. They see only the shared cards, each on its own, and edit their content with an editor share. The order, merges and threads stay with the deck's editors.
- **Assignees** check the item assigned to them, and see it among their items.

`deck.access(for:to:)` answers for a thread, card or item (strongest access wins); `deck.visibility(for:)` says whether someone sees the deck or only shared parts. A `Person` is opaque; whoever uses the library decides what it identifies.

Tests: `sbm test` (TestFlows, `t_threads`).

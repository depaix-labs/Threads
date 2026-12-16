import Errors

extension Title.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.title"

    public var errorCode: String {
        switch self {
        case .blank: return "blank"
        case .long: return "long"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .blank:
            return .init(message: "A title can't be empty.")
        case .long(let count):
            return .init(message: "Not a valid title.", reason: "It has \(count) characters; at most \(Title.limit).")
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Note.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.note"

    public var errorCode: String {
        switch self {
        case .blank: return "blank"
        case .long: return "long"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .blank:
            return .init(message: "A note can't be empty.", recoverySuggestion: "Leave it out instead.")
        case .long(let count):
            return .init(message: "Not a valid note.", reason: "It has \(count) characters; at most \(Note.limit).")
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Rank.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.rank"

    public var errorCode: String {
        switch self {
        case .empty: return "empty"
        case .long: return "long"
        case .digit: return "digit"
        case .zero: return "trailing_zero"
        case .unordered: return "unordered"
        }
    }

    public var errorPresentation: ErrorPresentation {
        .init(message: "Not a valid rank.", reason: reason)
    }

    private var reason: String {
        switch self {
        case .empty:
            return "It is empty."
        case .long(let count):
            return "It has \(count) digits; at most \(Rank.limit)."
        case .digit(let character):
            return "'\(character)' is not one of 0-9, A-Z, a-z."
        case .zero:
            return "It ends in 0, which would make it the same place as without it."
        case .unordered(let lower, let upper):
            return "No rank lies between \(lower) and \(upper): the lower one must come first."
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Due.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.due"

    public var errorCode: String {
        "imprecise"
    }

    public var errorPresentation: ErrorPresentation {
        .init(message: "A card is due on a day or in a month.", reason: "Only a year, or no date, was given.")
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension SourceKey.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.source"

    public var errorCode: String {
        "malformed"
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .malformed(let value):
            return .init(
                message: "Not a valid source.",
                reason: "'\(value)' is not lowercase words joined by dots.",
                recoverySuggestion: "Name the system and the kind of record, like crm.client.",
                reasonSensitivity: .potentially_sensitive
            )
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Reference.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.reference"

    public var errorCode: String {
        switch self {
        case .source(let error): return "source_" + error.errorCode
        case .key: return "key"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .source(let error):
            return error.errorPresentation
        case .key:
            return .init(message: "Not a valid reference.", reason: "Its key is empty or longer than \(Reference.limit) characters.")
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Deck.Checklist.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.checklist"

    public var errorCode: String {
        switch self {
        case .duplicate: return "duplicate"
        case .deep: return "deep"
        case .checkedParent: return "checked_parent"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .duplicate(let item):
            return .init(message: "Not a valid checklist.", reason: "Item \(item) appears twice.")
        case .deep(let item):
            return .init(message: "Not a valid checklist.", reason: "Item \(item) is nested deeper than \(Deck.Checklist.depth) levels.")
        case .checkedParent(let item):
            return .init(message: "Not a valid checklist.", reason: "Item \(item) has children and a check; only items without children are checked.")
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Deck.Error: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.deck"

    public var errorCode: String {
        switch self {
        case .version: return "version"
        case .ownerListed: return "owner_listed"
        case .duplicateMember: return "duplicate_member"
        case .mainThreads: return "main_threads"
        case .duplicate: return "duplicate"
        case .unknownThread: return "unknown_thread"
        case .duplicateRank: return "duplicate_rank"
        case .anchor: return "anchor"
        case .mergedOpen: return "merged_open"
        case .mergeOrder: return "merge_order"
        }
    }

    public var errorPresentation: ErrorPresentation {
        .init(message: "Not a valid deck.", reason: reason)
    }

    private var reason: String {
        switch self {
        case .version(let version):
            return "Its version is \(version); versions start at 0."
        case .ownerListed:
            return "The owner is also listed as a member."
        case .duplicateMember(let person):
            return "\(person) is listed twice."
        case .mainThreads(let count):
            return "It has \(count) main threads; a deck has exactly one."
        case .duplicate(let id):
            return "\(id) is used twice."
        case .unknownThread(let card, let thread):
            return "Card \(card) is on thread \(thread), which isn't in the deck."
        case .duplicateRank(let rank):
            return "Two cards have rank \(rank)."
        case .anchor(let thread, let card):
            return "Side thread \(thread) forks from or merges into \(card), which isn't a main-thread card."
        case .mergedOpen(let thread, let card):
            return "Side thread \(thread) is merged, but its card \(card) is still open."
        case .mergeOrder(let thread, let card):
            return "Card \(card) of side thread \(thread) is open but ranks at or below the card its thread merges into."
        }
    }

    public var errorDisposition: ErrorDisposition? {
        .invalid_input
    }
}

extension Deck.Refusal: SemanticError, ErrorNamespaced, ErrorDispositionProviding {
    public static let errorNamespace = "threads.change"

    public var errorCode: String {
        switch self {
        case .denied: return "denied"
        case .ownerOnly: return "owner_only"
        case .unknownCard: return "unknown_card"
        case .unknownThread: return "unknown_thread"
        case .unknownSubject: return "unknown_subject"
        case .unknownItem: return "unknown_item"
        case .unknownMember: return "unknown_member"
        case .unknownShare: return "unknown_share"
        case .unknownReference: return "unknown_reference"
        case .taken: return "taken"
        case .memberTaken: return "member_taken"
        case .finished: return "finished"
        case .edge: return "edge"
        case .alreadyNext: return "already_next"
        case .parent: return "parent"
        case .mainThread: return "main_thread"
        case .open: return "open"
        case .anchored: return "anchored"
        case .checklist(let error): return "checklist_" + error.errorCode
        case .rank(let error): return "rank_" + error.errorCode
        case .invalid(let error): return "invalid_" + error.errorCode
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .checklist(let error):
            return error.errorPresentation
        case .rank(let error):
            return error.errorPresentation
        case .invalid(let error):
            return .init(message: "The change would leave the deck invalid.", reason: error.errorPresentation.reason)
        default:
            return .init(message: "The change wasn't made.", reason: reason)
        }
    }

    private var reason: String? {
        switch self {
        case .denied(let person): return "\(person) has no access that covers this change."
        case .ownerOnly: return "Only the deck's owner manages its members and shares."
        case .unknownCard(let card): return "Card \(card) isn't in the deck."
        case .unknownThread(let thread): return "Thread \(thread) isn't in the deck."
        case .unknownSubject(let subject): return "Subject \(subject) isn't in the deck."
        case .unknownItem(let item): return "Item \(item) isn't in the deck."
        case .unknownMember(let person): return "\(person) isn't a member."
        case .unknownShare(let person): return "Nothing there is shared with \(person)."
        case .unknownReference: return "That reference isn't attached there."
        case .taken(let id): return "\(id) is already used in the deck."
        case .memberTaken(let person): return "\(person) is already the owner or a member."
        case .finished(let card): return "Card \(card) is done; done cards stay where they are."
        case .edge(let card): return "Card \(card) has no open card to step past that way."
        case .alreadyNext(let card): return "Card \(card) is already next."
        case .parent(let item): return "Item \(item) has children; its state follows from theirs."
        case .mainThread(let thread): return "Thread \(thread) is the main thread."
        case .open(let thread): return "Side thread \(thread) still has open cards."
        case .anchored(let card): return "A side thread forks from or merges into card \(card)."
        case .checklist, .rank, .invalid: return nil
        }
    }

    public var errorDisposition: ErrorDisposition? {
        switch self {
        case .denied, .ownerOnly: return .requires_access
        default: return .invalid_input
        }
    }
}

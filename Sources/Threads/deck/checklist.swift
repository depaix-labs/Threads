import Primitives

public extension Deck {
    /// A subject's items as a tree: at most three levels, and checks only
    /// on leaves.
    struct Checklist: CodableInvariant, Sendable, Hashable {
        public static let depth = 3
        public static let empty = Checklist(checked: Tree())

        public let raw: Tree<Item>

        public init(_ raw: Tree<Item>) throws(Checklist.Error) {
            var seen: Set<Item.Identifier> = []
            try Self.validate(raw.roots, level: 1, seen: &seen)
            self.raw = raw
        }

        private init(checked raw: Tree<Item>) {
            self.raw = raw
        }

        /// Items without children, depth first.
        public var leaves: [Item] {
            Self.leaves(raw.roots)
        }

        /// Every item, depth first.
        public var items: [Item] {
            Self.items(raw.roots)
        }

        public func contains(
            _ id: Item.Identifier
        ) -> Bool {
            items.contains { $0.id == id }
        }

        private static func validate(
            _ nodes: [Tree<Item>.Node],
            level: Int,
            seen: inout Set<Item.Identifier>
        ) throws(Checklist.Error) {
            for node in nodes {
                guard seen.insert(node.value.id).inserted else {
                    throw .duplicate(node.value.id)
                }
                guard level <= depth else {
                    throw .deep(node.value.id)
                }
                guard node.children.isEmpty || node.value.check == nil else {
                    throw .checkedParent(node.value.id)
                }
                try validate(node.children, level: level + 1, seen: &seen)
            }
        }

        private static func leaves(
            _ nodes: [Tree<Item>.Node]
        ) -> [Item] {
            nodes.flatMap { $0.children.isEmpty ? [$0.value] : leaves($0.children) }
        }

        private static func items(
            _ nodes: [Tree<Item>.Node]
        ) -> [Item] {
            nodes.flatMap { [$0.value] + items($0.children) }
        }

        public enum Error: Swift.Error, Sendable, Hashable {
            case duplicate(Item.Identifier)
            case deep(Item.Identifier)
            case checkedParent(Item.Identifier)
        }
    }
}

import Foundation

public enum StudyScope: Equatable, Hashable, Sendable {
    case all
    case uncategorized
    case categoryPrefix([String])
    case customGroup(name: String, prefixes: [[String]])
    case cardIDs(Set<String>)

    public func matches(card: CardDTO) -> Bool {
        switch self {
        case .all:
            true
        case .uncategorized:
            card.categoryPath.isEmpty
        case .categoryPrefix(let prefix):
            Self.path(card.categoryPath, hasPrefix: prefix)
        case .customGroup(_, let prefixes):
            prefixes.contains { Self.path(card.categoryPath, hasPrefix: $0) }
        case .cardIDs(let ids):
            ids.contains(card.id)
        }
    }

    public static func path(_ path: [String], hasPrefix prefix: [String]) -> Bool {
        guard !prefix.isEmpty, path.count >= prefix.count else { return false }
        return zip(path, prefix).allSatisfy { lhs, rhs in
            lhs.caseInsensitiveCompare(rhs) == .orderedSame
        }
    }
}

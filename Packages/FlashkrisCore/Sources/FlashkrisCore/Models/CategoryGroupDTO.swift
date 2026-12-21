import Foundation

public struct CategoryGroupDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let categoryPrefixes: [[String]]
    public let updatedAt: String
    public let deleted: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case categoryPrefixes = "category_prefixes"
        case updatedAt = "updated_at"
        case deleted
    }

    public init(
        id: String,
        name: String,
        categoryPrefixes: [[String]],
        updatedAt: String,
        deleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.categoryPrefixes = categoryPrefixes
        self.updatedAt = updatedAt
        self.deleted = deleted
    }
}

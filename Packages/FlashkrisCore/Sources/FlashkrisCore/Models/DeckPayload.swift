import Foundation

public struct DeckPayload: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let language: String
    public let version: Int
    public let updatedAt: String?
    public let cards: [CardDTO]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case language
        case version
        case updatedAt = "updated_at"
        case cards
    }

    public init(
        id: String,
        name: String,
        description: String = "",
        language: String = "en-US",
        version: Int = 1,
        updatedAt: String? = nil,
        cards: [CardDTO]
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.language = language
        self.version = version
        self.updatedAt = updatedAt
        self.cards = cards
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        self.language = try container.decodeIfPresent(String.self, forKey: .language) ?? "en-US"
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        self.cards = try container.decode([CardDTO].self, forKey: .cards)
    }
}

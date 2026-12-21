import Foundation

public struct DeckSummaryDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let language: String
    public let version: Int
    public let cardCount: Int
    public let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case language
        case version
        case cardCount = "card_count"
        case updatedAt = "updated_at"
    }
}

import Foundation

public struct SyncReviewsResponseDTO: Codable, Sendable {
    public let reviewsInserted: Int
    public let reviewsDuplicate: Int
    public let cardStatesUpserted: Int
    public let serverTime: String

    enum CodingKeys: String, CodingKey {
        case reviewsInserted = "reviews_inserted"
        case reviewsDuplicate = "reviews_duplicate"
        case cardStatesUpserted = "card_states_upserted"
        case serverTime = "server_time"
    }
}

import Foundation

public struct SyncReviewsRequestDTO: Codable, Sendable {
    public let reviews: [ReviewLogDTO]
    public let cardStates: [CardStateDTO]

    enum CodingKeys: String, CodingKey {
        case reviews
        case cardStates = "card_states"
    }

    public init(reviews: [ReviewLogDTO], cardStates: [CardStateDTO]) {
        self.reviews = reviews
        self.cardStates = cardStates
    }
}

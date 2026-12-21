import Foundation

public struct SyncStateResponseDTO: Codable, Sendable {
    public let serverTime: String
    public let reviews: [ReviewLogDTO]
    public let cardStates: [CardStateDTO]
    public let groups: [CategoryGroupDTO]
    public let settings: UserSettingsDTO?

    enum CodingKeys: String, CodingKey {
        case serverTime = "server_time"
        case reviews
        case cardStates = "card_states"
        case groups
        case settings
    }
}

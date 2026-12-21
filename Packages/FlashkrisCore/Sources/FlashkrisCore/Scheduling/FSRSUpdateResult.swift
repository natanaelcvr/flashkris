import Foundation

public struct FSRSUpdateResult: Sendable, Equatable {
    public let updatedState: CardStateDTO
    public let rating: Int

    public init(updatedState: CardStateDTO, rating: Int) {
        self.updatedState = updatedState
        self.rating = rating
    }
}

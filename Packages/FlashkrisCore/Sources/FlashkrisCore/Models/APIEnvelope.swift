import Foundation

public struct APIEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public let success: Bool
    public let data: T?
    public let error: String?
}

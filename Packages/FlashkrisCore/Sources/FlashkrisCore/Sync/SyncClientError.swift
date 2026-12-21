import Foundation

public enum SyncClientError: Error, LocalizedError, Sendable {
    case invalidURL(String)
    case unauthorized
    case httpStatus(Int, String)
    case missingPayload

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let url): "Invalid server URL: \(url)"
        case .unauthorized: "Unauthorized: verify your TVBox API token."
        case .httpStatus(let code, let message): "Server returned HTTP \(code): \(message)"
        case .missingPayload: "Server returned an empty payload."
        }
    }
}

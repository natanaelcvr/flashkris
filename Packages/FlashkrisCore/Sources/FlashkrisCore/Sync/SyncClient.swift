import Foundation

public enum SyncClientError: Error, LocalizedError, Sendable {
    case invalidURL(String)
    case unauthorized
    case httpStatus(Int, String)
    case missingPayload

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let url): return "Invalid server URL: \(url)"
        case .unauthorized: return "Unauthorized: verify your TVBox API token."
        case .httpStatus(let code, let message): return "Server returned HTTP \(code): \(message)"
        case .missingPayload: return "Server returned an empty payload."
        }
    }
}

public struct SyncClient: Sendable {
    private let baseURL: URL
    private let apiToken: String
    private let session: URLSession

    public init(baseURLString: String, apiToken: String, session: URLSession = .shared) throws {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed), let scheme = url.scheme, (scheme == "http" || scheme == "https") else {
            throw SyncClientError.invalidURL(baseURLString)
        }
        self.baseURL = url
        self.apiToken = apiToken
        self.session = session
    }

    public func healthCheck() async throws -> Bool {
        let url = baseURL.appendingPathComponent("healthz")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 5
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { return false }
        return http.statusCode == 200
    }

    public func listDecks() async throws -> [DeckSummaryDTO] {
        try await send(path: "/v1/decks", method: "GET")
    }

    public func fetchDeck(id: String) async throws -> DeckPayload {
        try await send(path: "/v1/decks/\(id)", method: "GET")
    }

    public func pushReviews(
        reviews: [ReviewLogDTO],
        cardStates: [CardStateDTO]
    ) async throws -> SyncReviewsResponseDTO {
        let body = SyncReviewsRequestDTO(reviews: reviews, cardStates: cardStates)
        return try await send(path: "/v1/sync/reviews", method: "POST", body: body)
    }

    public func pullState(since: String? = nil) async throws -> SyncStateResponseDTO {
        var queryItems: [URLQueryItem] = []
        if let since, !since.isEmpty {
            queryItems.append(URLQueryItem(name: "since", value: since))
        }
        return try await send(path: "/v1/sync/state", method: "GET", queryItems: queryItems)
    }

    public func upsertGroup(_ group: CategoryGroupDTO) async throws -> CategoryGroupDTO {
        try await send(path: "/v1/groups/\(group.id)", method: "PUT", body: group)
    }

    public func upsertSettings(_ settings: UserSettingsDTO) async throws -> UserSettingsDTO {
        try await send(path: "/v1/sync/settings", method: "PUT", body: settings)
    }

    private func send<Response: Codable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> Response {
        try await performRequest(path: path, method: method, queryItems: queryItems, bodyData: nil)
    }

    private func send<Body: Encodable, Response: Codable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Body
    ) async throws -> Response {
        let data = try JSONEncoder().encode(body)
        return try await performRequest(path: path, method: method, queryItems: queryItems, bodyData: data)
    }

    private func performRequest<Response: Codable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem],
        bodyData: Data?
    ) async throws -> Response {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw SyncClientError.invalidURL(baseURL.absoluteString)
        }
        components.path = path
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw SyncClientError.invalidURL(path)
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("Bearer \(apiToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SyncClientError.httpStatus(0, "No HTTP response")
        }
        if http.statusCode == 401 {
            throw SyncClientError.unauthorized
        }

        let envelope = try? JSONDecoder().decode(APIEnvelope<Response>.self, from: data)
        guard (200...299).contains(http.statusCode) else {
            let message = envelope?.error ?? String(data: data, encoding: .utf8) ?? "Unknown error"
            throw SyncClientError.httpStatus(http.statusCode, message)
        }

        guard let payload = envelope?.data else {
            throw SyncClientError.missingPayload
        }
        return payload
    }
}

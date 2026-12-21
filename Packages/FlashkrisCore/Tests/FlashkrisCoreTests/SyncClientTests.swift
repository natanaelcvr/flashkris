import Foundation
import XCTest
@testable import FlashkrisCore

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class SyncClientTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        session = URLSession(configuration: config)
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        session = nil
        super.tearDown()
    }

    func testHealthCheckReturnsTrueOnHTTP200() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/healthz")
            XCTAssertEqual(request.httpMethod, "GET")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"status":"ok"}"#.utf8))
        }

        let client = try SyncClient(baseURLString: "http://100.64.0.10:8080/", apiToken: "secret", session: session)
        let ok = try await client.healthCheck()
        XCTAssertTrue(ok)
    }

    func testListDecksAttachesBearerTokenAndDecodesEnvelope() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/v1/decks")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token")
            let json = """
            {
              "success": true,
              "data": [
                {
                  "id": "usmle-1",
                  "name": "USMLE Sample",
                  "description": "Starter",
                  "language": "en-US",
                  "version": 2,
                  "card_count": 5,
                  "updated_at": "2026-12-20T12:00:00Z"
                }
              ]
            }
            """
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let client = try SyncClient(baseURLString: "http://100.64.0.10:8080", apiToken: "secret-token", session: session)
        let decks = try await client.listDecks()
        XCTAssertEqual(decks.count, 1)
        XCTAssertEqual(decks[0].id, "usmle-1")
        XCTAssertEqual(decks[0].version, 2)
        XCTAssertEqual(decks[0].cardCount, 5)
    }

    func testUnauthorizedThrowsSpecificError() async throws {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"success":false,"error":"unauthorized"}"#.utf8))
        }

        let client = try SyncClient(baseURLString: "http://100.64.0.10:8080", apiToken: "bad", session: session)
        do {
            _ = try await client.listDecks()
            XCTFail("Expected SyncClientError.unauthorized")
        } catch SyncClientError.unauthorized {
            // expected
        }
    }

    func testPullStatePassesSinceQueryAndUpsertsGroupAndSettings() async throws {
        MockURLProtocol.requestHandler = { request in
            switch request.url?.path {
            case "/v1/sync/state":
                XCTAssertEqual(request.httpMethod, "GET")
                XCTAssertTrue(request.url?.query?.contains("since=2026-12-20T10:00:00Z") == true)
                let json = """
                {
                  "success": true,
                  "data": {
                    "server_time": "2026-12-20T12:00:00Z",
                    "reviews": [],
                    "card_states": [],
                    "groups": [],
                    "settings": {
                      "daily_goal_cards": 60,
                      "daily_new_cards_limit": 25,
                      "speech_rate": 0.52,
                      "voice_identifier": null,
                      "updated_at": "2026-12-20T11:55:00Z"
                    }
                  }
                }
                """
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, Data(json.utf8))

            case "/v1/groups/g1":
                XCTAssertEqual(request.httpMethod, "PUT")
                let json = """
                {
                  "success": true,
                  "data": {
                    "id": "g1",
                    "name": "Cardio + Renal",
                    "category_prefixes": [["Internal Medicine", "Cardiology"]],
                    "updated_at": "2026-12-20T12:00:00Z",
                    "deleted": false
                  }
                }
                """
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, Data(json.utf8))

            case "/v1/sync/settings":
                XCTAssertEqual(request.httpMethod, "PUT")
                let json = """
                {
                  "success": true,
                  "data": {
                    "daily_goal_cards": 60,
                    "daily_new_cards_limit": 25,
                    "speech_rate": 0.52,
                    "voice_identifier": null,
                    "updated_at": "2026-12-20T12:00:00Z"
                  }
                }
                """
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, Data(json.utf8))

            default:
                XCTFail("Unexpected path: \(request.url?.path ?? "nil")")
                let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            }
        }

        let client = try SyncClient(baseURLString: "http://100.64.0.10:8080", apiToken: "tok", session: session)

        let state = try await client.pullState(since: "2026-12-20T10:00:00Z")
        XCTAssertEqual(state.serverTime, "2026-12-20T12:00:00Z")
        XCTAssertEqual(state.settings?.dailyGoalCards, 60)

        let group = try await client.upsertGroup(CategoryGroupDTO(
            id: "g1",
            name: "Cardio + Renal",
            categoryPrefixes: [["Internal Medicine", "Cardiology"]],
            updatedAt: "2026-12-20T12:00:00Z",
            deleted: false
        ))
        XCTAssertEqual(group.name, "Cardio + Renal")

        let savedSettings = try await client.upsertSettings(UserSettingsDTO(
            dailyGoalCards: 60,
            dailyNewCardsLimit: 25,
            speechRate: 0.52,
            voiceIdentifier: nil,
            updatedAt: "2026-12-20T12:00:00Z"
        ))
        XCTAssertEqual(savedSettings.dailyNewCardsLimit, 25)
    }

    func testBaseURLWithSubpathPreservesPrefixAcrossEndpoints() async throws {
        var seenPaths: [String] = []
        MockURLProtocol.requestHandler = { request in
            let path = request.url?.path ?? ""
            seenPaths.append(path)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            if path == "/flashkris/healthz" {
                return (response, Data(#"{"status":"ok"}"#.utf8))
            }
            return (response, Data(#"{"success":true,"data":[]}"#.utf8))
        }

        let client = try SyncClient(
            baseURLString: "https://tvbox.tailnet.ts.net/flashkris/",
            apiToken: "tok",
            session: session
        )
        let ok = try await client.healthCheck()
        let decks = try await client.listDecks()

        XCTAssertTrue(ok)
        XCTAssertTrue(decks.isEmpty)
        XCTAssertEqual(seenPaths, ["/flashkris/healthz", "/flashkris/v1/decks"])
    }
}

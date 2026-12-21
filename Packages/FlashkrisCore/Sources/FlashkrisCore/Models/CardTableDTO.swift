import Foundation

public struct CardTableDTO: Codable, Sendable, Equatable, Hashable {
    public let headers: [String]
    public let rows: [[String]]

    public init(headers: [String], rows: [[String]]) {
        self.headers = headers
        self.rows = rows
    }
}

import Foundation

/// Value-type ISO-8601 formatting and parsing backed by `Date.ISO8601FormatStyle` (Sendable, thread-safe, zero legacy Formatter allocation).
public enum ISO8601: Sendable {
    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standardStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    public static func format(_ date: Date) -> String {
        date.formatted(fractionalStyle)
    }

    public static func parse(_ string: String) -> Date? {
        if let date = try? fractionalStyle.parse(string) {
            return date
        }
        return try? standardStyle.parse(string)
    }

    /// Chronological Last-Write-Wins comparison that safely handles mixed fractional-second and timezone-offset formats.
    public static func isNewerOrEqual(_ candidate: String, than existing: String) -> Bool {
        if let candidateDate = parse(candidate), let existingDate = parse(existing) {
            return candidateDate >= existingDate
        }
        return candidate >= existing
    }
}

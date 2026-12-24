import Foundation

/// Holds TTS-normalized speech text alongside a UTF-16 character origin map back to the original display text.
public struct NormalizedSpeech: Sendable, Equatable {
    public let originalText: String
    public let spokenText: String
    private let origins: [NSRange?]

    init(originalText: String, spokenText: String, origins: [NSRange?]) {
        self.originalText = originalText
        self.spokenText = spokenText
        self.origins = origins
    }

    /// Maps a UTF-16 `NSRange` reported by `AVSpeechSynthesizer` on `spokenText` back to the corresponding
    /// trimmed UTF-16 `NSRange` inside `originalText`, or `nil` when the spoken token is synthetic (e.g. an inserted pause).
    public func originalRange(forSpokenRange spokenRange: NSRange) -> NSRange? {
        guard spokenRange.location != NSNotFound,
              spokenRange.length > 0,
              !origins.isEmpty else {
            return nil
        }

        let start = max(0, min(spokenRange.location, origins.count))
        let end = max(start, min(spokenRange.location + spokenRange.length, origins.count))
        guard start < end else { return nil }

        var minLocation = Int.max
        var maxEnd = Int.min
        for index in start..<end {
            guard let origin = origins[index], origin.length > 0 else { continue }
            minLocation = min(minLocation, origin.location)
            maxEnd = max(maxEnd, origin.location + origin.length)
        }

        guard minLocation < maxEnd else { return nil }

        let nsOriginal = originalText as NSString
        var trimmedStart = minLocation
        var trimmedEnd = min(maxEnd, nsOriginal.length)
        let whitespace = CharacterSet.whitespacesAndNewlines

        while trimmedStart < trimmedEnd,
              let scalar = UnicodeScalar(nsOriginal.character(at: trimmedStart)),
              whitespace.contains(scalar) {
            trimmedStart += 1
        }
        while trimmedEnd > trimmedStart,
              let scalar = UnicodeScalar(nsOriginal.character(at: trimmedEnd - 1)),
              whitespace.contains(scalar) {
            trimmedEnd -= 1
        }

        guard trimmedStart < trimmedEnd else { return nil }
        return NSRange(location: trimmedStart, length: trimmedEnd - trimmedStart)
    }
}

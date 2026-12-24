import Foundation

/// Normalizes flashcard text exclusively for AVSpeechSynthesizer TTS playback while keeping displayed text unaltered.
public enum SpeechTextNormalizer: Sendable {
    private enum TemplatePart: Sendable {
        case literal(String)
        case group(Int)
    }

    private struct Rule: Sendable {
        let regex: NSRegularExpression
        let parts: [TemplatePart]
        let mapLiteralToOrigin: Bool
        let mapGroupsToFullMatch: Bool

        init?(
            _ pattern: String,
            _ template: String,
            mapLiteralToOrigin: Bool = true,
            mapGroupsToFullMatch: Bool = false
        ) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            self.regex = regex
            self.parts = Self.parseTemplate(template)
            self.mapLiteralToOrigin = mapLiteralToOrigin
            self.mapGroupsToFullMatch = mapGroupsToFullMatch
        }

        private static func parseTemplate(_ template: String) -> [TemplatePart] {
            var parts: [TemplatePart] = []
            var currentLiteral = ""
            var index = template.startIndex

            while index < template.endIndex {
                let ch = template[index]
                let nextIndex = template.index(after: index)
                if ch == "$",
                   nextIndex < template.endIndex,
                   let digit = template[nextIndex].wholeNumberValue,
                   digit > 0 {
                    if !currentLiteral.isEmpty {
                        parts.append(.literal(currentLiteral))
                        currentLiteral = ""
                    }
                    parts.append(.group(digit))
                    index = template.index(after: nextIndex)
                } else {
                    currentLiteral.append(ch)
                    index = nextIndex
                }
            }
            if !currentLiteral.isEmpty {
                parts.append(.literal(currentLiteral))
            }
            return parts
        }
    }

    private static let preRules: [Rule] = [
        Rule(#"\r\n"#, "\n"),
        Rule("\u{00A0}", " "),
        Rule("\u{00AD}", ""),
        Rule(#"⁺"#, "+"),
        Rule(#"⁻"#, "-"),
        Rule(#"¹"#, "1"),
        Rule(#"²"#, "2"),
        Rule(#"³"#, "3"),
        Rule(#"₂"#, "2"),
        Rule(#"₃"#, "3"),
        Rule(#"₄"#, "4"),
        // Line-based cleanup: turn standalone "--" / "---" separators into clean sentence breaks.
        Rule(#"(?m)^[ \t]+|[ \t]+$"#, ""),
        Rule(#"(?m)(?<=[.!?])\n+-{2,3}(?:\n|$)"#, "\n"),
        Rule(#"(?m)\n+-{2,3}(?:\n|$)"#, ".\n"),
        Rule(#"(?m)^-{2,3}(?:\n|$)"#, ""),
        Rule(#"\n{2,}"#, "\n"),
        Rule(#"^\n+|\n+$"#, ""),
    ].compactMap { $0 }

    /// Precompiled regex pipeline evaluated once per process instead of recompiling ~95 patterns per utterance.
    private static let bodyRules: [Rule] = [
        // Normalize arrows (including MS Word " à " and macron "¯" artifacts) and comparison markers.
        Rule(#"(?i)\bor\s*↔"#, "or no change"),
        Rule(#"↔(?=\s*[),.;:?]|$)"#, "no change"),
        Rule(#"(?m)(?:^|(?<=[.,;:?!(/\-–]))\s*↔\s*"#, " no change in "),
        Rule(#"\s*↔\s*"#, " reversible with "),
        Rule(#"\s*<-+>\s*"#, " versus "),
        Rule(#"\s*-+>\s*|\s*→\s*|\s+à\s+"#, ", leads to, "),
        Rule(#"\s*←\s*"#, ", caused by, "),
        Rule(#"↑(?=\s*(?:or\b|[),.;:?]|$))"#, "increased"),
        Rule(#"↓(?=\s*(?:or\b|[),.;:?]|$))"#, "decreased"),
        Rule(#"↑\s*"#, "increased "),
        Rule(#"↓\s*"#, "decreased "),
        Rule(#"(?i)\bis\s+or\s+¯"#, "is high or low"),
        Rule(#"(?<!\w)¯(?!\w)"#, "low"),
        Rule(#"(?m)\s+--\s+"#, ". "),

        // Translocations such as t(9;22) or t(8;14), radioiodine 131I, OCR ordinals like 3^{rd}, and Greek symbols.
        Rule(#"\bt\((\d+);(\d+)\)"#, "translocation $1 $2"),
        Rule(#"(\d+)\^\{?(st|nd|rd|th)\}?"#, "$1$2"),
        Rule(#"\b131I\b"#, "iodine 131"),
        Rule(#"\bIFN-?γ\b"#, "interferon gamma"),
        Rule(#"γ"#, " gamma "),
        Rule(#"β(\d+)"#, "beta $1"),
        Rule(#"β"#, " beta "),
        Rule(#"α(\d+)"#, "alpha $1"),
        Rule(#"α"#, " alpha "),
        Rule(#"Δ"#, "delta "),

        // Percentages shorthand such as "The %s represent...".
        Rule(#"(?<=^|\s)%s(?=\s|[.,;:!?]|$)"#, "percentages"),

        // Adrenal diagram combos ("#/letter", "1/A".."4/D") and exam shorthand ("2CK").
        Rule(#"#/letter\b"#, "number and letter"),
        Rule(#"\b([1-4])/([A-D])\b"#, "$1 $2"),
        Rule(#"\b2CK/3\b"#, "Step 2 CK or 3"),
        Rule(#"\b2CK\b"#, "Step 2 CK"),

        // Units, inequalities, and temperatures (run before age+sex shorthand so "96. 8F" is not misread as "8F").
        Rule(#">(\d+(?:\.\d+)?)\s*ms\b"#, "greater than $1 milliseconds"),
        Rule(#"<(\d+(?:\.\d+)?)\s*ms\b"#, "less than $1 milliseconds"),
        Rule(#">=\s*(\d+(?:\.\d+)?)"#, "greater than or equal to $1"),
        Rule(#"<=\s*(\d+(?:\.\d+)?)"#, "less than or equal to $1"),
        Rule(#"(?<![-=<])>\s*(\d+(?:\.\d+)?)"#, "greater than $1"),
        Rule(#"(?<![-])<\s*(\d+(?:\.\d+)?)"#, "less than $1"),
        Rule(#"(?<=[A-Za-z0-9])\s+>\s+(?=[A-Za-z])"#, " greater than "),
        Rule(#"(?<=[A-Za-z0-9])\s+<\s+(?=[A-Za-z])"#, " less than "),
        Rule(#"\b(\d+)\.\s+(\d+)\s*F\b"#, "$1.$2 degrees Fahrenheit"),
        Rule(#"(?i)(fever(?:\s+of)?\s+|temp(?:erature)?(?:\s+of)?\s+)(\d{2,3}(?:\.\d+)?)\s*F\b"#, "$1$2 degrees Fahrenheit"),
        Rule(#"\b(9\d(?:\.\d+)?|10\d(?:\.\d+)?)\s*F\b"#, "$1 degrees Fahrenheit"),
        Rule(#"(?i)(less than\s+|greater than\s+|temp(?:erature)?(?:\s+of)?\s+)(\d{2}(?:\.\d+)?)\s*C\b"#, "$1$2 degrees Celsius"),

        // Heights such as "6' 5\"" before delimiter rules treat '"' as a quote.
        Rule(#"\b(\d+)'\s*(\d+)\""#, "$1 feet $2 inches"),
        // Age + sex shorthand such as "35F" or "72M" (only clean 2-digit/3-digit integers).
        Rule(#"(?<![\d.])\b([1-9]\d?)F\b"#, "$1 year old female"),
        Rule(#"(?<![\d.])\b([1-9]\d?)M\b"#, "$1 year old male"),

        // Clinical & lab units.
        Rule(#"\b(\d+)/000\b"#, "$1,000"),
        Rule(#"\b(\d+(?:-\d+)?)k\s*/\s*mL\b"#, "$1 thousand per milliliter"),
        Rule(#"\b(\d+(?:-\d+)?)k\s*/\s*uL\b"#, "$1 thousand per microliter"),
        Rule(#"\b(\d+)\s*-\s*(\d+)k\b"#, "$1 to $2 thousand"),
        Rule(#"\b(\d+)k\b"#, "$1 thousand"),
        Rule(#"\bNR\b"#, "normal range"),
        Rule(#"(?i)\bWBCs/mL\b"#, "white blood cells per milliliter"),
        Rule(#"(?i)\bmg/dL/hour\b"#, "milligrams per deciliter per hour"),
        Rule(#"(?i)\bmg/dL\b"#, "milligrams per deciliter"),
        Rule(#"(?i)\bmEq/L\b"#, "milliequivalents per liter"),
        Rule(#"(?i)\bmOsm/kg\b"#, "milliosmoles per kilogram"),
        Rule(#"(?i)\bU/L\b"#, "units per liter"),
        Rule(#"(?i)(\d[\d,]*)\s*/\s*uL\b"#, "$1 per microliter"),
        Rule(#"(?i)(\d[\d,]*)\s*/\s*mL\b"#, "$1 per milliliter"),
        Rule(#"(?i)\bRBCs/hpf\b"#, "red blood cells per high power field"),
        Rule(#"\bFEV1/FVC\b"#, "FEV1 to FVC"),
        Rule(#"\bV/Q\b"#, "ventilation perfusion"),
        Rule(#"\bBUN/Cr\b"#, "BUN to creatinine"),
        Rule(#"\bALT/AST\b"#, "ALT to AST"),
        Rule(#"(?i)\bkcal/g\b"#, "kilocalories per gram"),
        Rule(#"(?i)\b(\d+(?:\.\d+)?)\s*mm\s*Hg\b"#, "$1 millimeters of mercury"),
        Rule(#"(?i)\bmm\s*Hg\b"#, "millimeters of mercury"),
        Rule(#"(?i)\bmL/day\b"#, "milliliters per day"),
        Rule(#"(?i)\bmL/hour\b"#, "milliliters per hour"),
        Rule(#"\b(\d+(?:\.\d+)?)\s*mL\b"#, "$1 milliliters"),
        Rule(#"(?i)\b(\d+(?:\.\d+)?)\s*cm\b"#, "$1 centimeters"),
        Rule(#"(?i)\b(\d+(?:\.\d+)?)\s*mm\b"#, "$1 millimeters"),
        Rule(#"(?i)\bmins\b"#, "minutes"),

        // Common Anki / USMLE shorthand that TTS mispronounces or spells awkwardly.
        Rule(#"\bHY\b"#, "high yield"),
        Rule(#"(?i)\baka\b"#, "also known as"),
        Rule(#"\bDx\b"#, "diagnosis"),
        Rule(#"\bHx\b"#, "history"),
        Rule(#"\bSx\b"#, "symptoms"),
        Rule(#"\bRx\b"#, "prescription"),
        Rule(#"\bTx\b"#, "treatment"),
        Rule(#"\bMOA\b"#, "mechanism of action"),
        Rule(#"\bBP\b"#, "blood pressure"),
        Rule(#"\bHR\b"#, "heart rate"),
        Rule(#"\bRR\b"#, "respiratory rate"),
        Rule(#"(?i)\babdo\b"#, "abdominal"),
        Rule(#"\bRUQ\b"#, "right upper quadrant"),
        Rule(#"\bRLQ\b"#, "right lower quadrant"),
        Rule(#"\bLLQ\b"#, "left lower quadrant"),
        Rule(#"\bLUQ\b"#, "left upper quadrant"),
        Rule(#"\bACEi\b"#, "ACE inhibitor"),
        Rule(#"(?i)\bAfib\b"#, "A fib"),
        Rule(#"(?i)\bAbx\b"#, "antibiotics"),
        Rule(#"(?i)\bvs\.?(?=\s|$)"#, "versus"),
        Rule(#"(?i)(?<!\w)w/"#, "with "),
        Rule(#"(?i)\bs/p\b"#, "status post"),
        Rule(#"(?i)\bh/o\b"#, "history of"),
        Rule(#"(?i)\bc/o\b"#, "complaining of"),
        Rule(#"\bQs\b"#, "questions"),
        Rule(#"\bQ\b"#, "question"),
        Rule(#"(?i)\bhisto\b"#, "histology"),
        Rule(#"(?i)\bbicarb\b"#, "bicarbonate"),
        Rule(#"\bpts\b"#, "patients"),
        Rule(#"\bpt\b"#, "patient"),
        Rule(#"(?i)(\d+)-yr\b"#, "$1 year"),
        Rule(#"(?i)\byr\b"#, "year"),
        Rule(#"(?i)(\d+)\s*-\s*(\d+)\s*year\b"#, "$1 to $2 year"),
        Rule(#"(?<!\w)1°(?!\w)"#, "primary"),
        Rule(#"(?<!\w)2°(?!\w)"#, "secondary"),
        Rule(#"(?<!\w)3°(?!\w)"#, "tertiary"),

        // Common electrolyte ions with + / - signs.
        Rule(#"(?<!\w)HCO3-(?!\w)"#, "bicarbonate"),
        Rule(#"(?<!\w)PO43-(?!\w)"#, "phosphate"),
        Rule(#"(?<!\w)2Cl-(?!\w)"#, "2 chloride"),
        Rule(#"(?<!\w)Cl-(?!\w)"#, "chloride"),
        Rule(#"(?<!\w)Ca2\+"#, "calcium"),
        Rule(#"(?<!\w)Mg2\+"#, "magnesium"),
        Rule(#"(?<!\w)Na\+"#, "sodium"),
        Rule(#"(?<!\w)K\+"#, "potassium"),
        Rule(#"(?<!\w)H\+"#, "hydrogen ion"),

        // Murmur grades, muscle strength & frequencies.
        Rule(#"\b11/10\b"#, "11 out of 10"),
        Rule(#"(?i)\b(\d+)/(\d+)\s+(?=(?:(?:[a-z]+\s+)?(?:times|questions)|criteria|SIGECAPS|strength|of|murmur|systolic|diastolic|holosystolic|pansystolic|mid-systolic|early|late|rumbling|blowing|harsh)\b)"#, "$1 out of $2 "),

        // Blood pressure readings.
        Rule(#"(?i)(blood pressure\s*(?:of|is|under|over|greater than|less than)?\s*|HTN\s*(?:of|is|greater than|less than)?\s*)(\d{2,3})\s*/\s*(\d{2,3})"#, "$1$2 over $3"),
        Rule(#"\b([12]\d{2})\s*/\s*([3-9]\d|1[0-4]\d)\b"#, "$1 over $2"),
    ].compactMap { $0 }

    private static let delimiterRules: [Rule] = [
        // Keep optional plural suffixes like "cell(s)" or "branch(es)" natural instead of adding pauses.
        Rule(#"(?i)(?<=[A-Za-z])\((e?s)\)"#, "$1", mapGroupsToFullMatch: true),
        // Replace matched "(...)" first with an opening pause so numbers inside parens (e.g. "(2CK/3)") are not treated as "3)".
        Rule(#"\(([^()\n]+)\)"#, ", $1 ", mapLiteralToOrigin: false),
        // Keep unpaired choice/list labels like "A) ..." or "1) ..." as clean pauses.
        Rule(#"(?m)(^|\s)([A-Za-z]|\d{1,2})\)(?=\s)"#, "$1$2,", mapLiteralToOrigin: false),
        // Add a natural comma pause at opening quotes/parentheses/brackets/braces and strip closing delimiters silently.
        Rule(#"“"#, ", ", mapLiteralToOrigin: false),
        Rule(#"”"#, " ", mapLiteralToOrigin: false),
        Rule(#"\"([^\"\n]+)\""#, ", $1 ", mapLiteralToOrigin: false),
        Rule(#"\""#, " ", mapLiteralToOrigin: false),
        Rule(#"[\(\[\{]"#, ", ", mapLiteralToOrigin: false),
        Rule(#"[\)\]\}]"#, " ", mapLiteralToOrigin: false),
    ].compactMap { $0 }

    private static let lineJoinRules: [Rule] = [
        Rule(#"(?m)[ \t]+$"#, "", mapLiteralToOrigin: false),
        Rule(#"(?m)^[ \t]+"#, "", mapLiteralToOrigin: false),
        Rule(#"(?<=[.!?:;])\n+"#, " ", mapLiteralToOrigin: false),
        Rule(#"\n+"#, ". ", mapLiteralToOrigin: false),
    ].compactMap { $0 }

    private static let cleanupRules: [Rule] = [
        Rule(#"\s+([.,;:!?])"#, "$1", mapLiteralToOrigin: false),
        Rule(#"([.:;?!])\s*,"#, "$1", mapLiteralToOrigin: false),
        Rule(#",\s*([.,;:!?])"#, "$1", mapLiteralToOrigin: false),
        Rule(#"(?:,\s*){2,}"#, ", ", mapLiteralToOrigin: false),
        Rule(#"\s{2,}"#, " ", mapLiteralToOrigin: false),
        Rule(#"\s+([.,;:!?])"#, "$1", mapLiteralToOrigin: false),
        Rule(#"^[\s,]+"#, "", mapLiteralToOrigin: false),
        Rule(#"[,\s]+$"#, "", mapLiteralToOrigin: false),
    ].compactMap { $0 }

    public static func normalize(_ text: String) -> String {
        normalizeWithMapping(text).spokenText
    }

    public static func normalizeWithMapping(_ text: String) -> NormalizedSpeech {
        let mutable = NSMutableString(string: text)
        var origins: [NSRange?] = (0..<mutable.length).map { NSRange(location: $0, length: 1) }

        for rule in preRules {
            apply(rule, to: mutable, origins: &origins)
        }
        for rule in bodyRules {
            apply(rule, to: mutable, origins: &origins)
        }
        for rule in delimiterRules {
            apply(rule, to: mutable, origins: &origins)
        }
        for rule in lineJoinRules {
            apply(rule, to: mutable, origins: &origins)
        }
        for rule in cleanupRules {
            apply(rule, to: mutable, origins: &origins)
        }

        return NormalizedSpeech(
            originalText: text,
            spokenText: mutable as String,
            origins: origins
        )
    }

    private static func apply(_ rule: Rule, to text: NSMutableString, origins: inout [NSRange?]) {
        let fullRange = NSRange(location: 0, length: text.length)
        let matches = rule.regex.matches(in: text as String, options: [], range: fullRange)
        guard !matches.isEmpty else { return }

        for match in matches.reversed() {
            let matchRange = match.range
            guard matchRange.location != NSNotFound else { continue }

            let matchedOrigin: NSRange?
            if rule.mapLiteralToOrigin {
                matchedOrigin = unionOrigin(in: origins, range: matchRange)
            } else {
                matchedOrigin = nil
            }

            let replacement = NSMutableString()
            var replacementOrigins: [NSRange?] = []

            for part in rule.parts {
                switch part {
                case .literal(let str):
                    let nsStr = str as NSString
                    replacement.append(str)
                    if nsStr.length > 0 {
                        replacementOrigins.append(contentsOf: repeatElement(matchedOrigin, count: nsStr.length))
                    }
                case .group(let groupIndex):
                    guard groupIndex < match.numberOfRanges else { continue }
                    let groupRange = match.range(at: groupIndex)
                    guard groupRange.location != NSNotFound, groupRange.length > 0 else { continue }
                    let groupText = text.substring(with: groupRange)
                    replacement.append(groupText)
                    if rule.mapGroupsToFullMatch {
                        replacementOrigins.append(
                            contentsOf: repeatElement(matchedOrigin, count: groupRange.length)
                        )
                    } else {
                        replacementOrigins.append(
                            contentsOf: origins[groupRange.location..<(groupRange.location + groupRange.length)]
                        )
                    }
                }
            }

            text.replaceCharacters(in: matchRange, with: replacement as String)
            origins.replaceSubrange(
                matchRange.location..<(matchRange.location + matchRange.length),
                with: replacementOrigins
            )
        }
    }

    private static func unionOrigin(in origins: [NSRange?], range: NSRange) -> NSRange? {
        guard range.length > 0 else { return nil }
        let start = max(0, range.location)
        let end = min(origins.count, range.location + range.length)
        guard start < end else { return nil }

        var minLoc = Int.max
        var maxEnd = Int.min
        for index in start..<end {
            guard let origin = origins[index], origin.length > 0 else { continue }
            minLoc = min(minLoc, origin.location)
            maxEnd = max(maxEnd, origin.location + origin.length)
        }
        guard minLoc < maxEnd else { return nil }
        return NSRange(location: minLoc, length: maxEnd - minLoc)
    }
}

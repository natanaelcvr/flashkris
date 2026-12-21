import Foundation

/// Normalizes flashcard text exclusively for AVSpeechSynthesizer TTS playback while keeping displayed text unaltered.
public enum SpeechTextNormalizer: Sendable {
    public static func normalize(_ text: String) -> String {
        var result = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{00AD}", with: "")
            .replacingOccurrences(of: "⁺", with: "+")
            .replacingOccurrences(of: "⁻", with: "-")
            .replacingOccurrences(of: "¹", with: "1")
            .replacingOccurrences(of: "²", with: "2")
            .replacingOccurrences(of: "³", with: "3")
            .replacingOccurrences(of: "₂", with: "2")
            .replacingOccurrences(of: "₃", with: "3")
            .replacingOccurrences(of: "₄", with: "4")

        // Line-based cleanup: turn standalone "--" separators into clean sentence breaks.
        let rawLines = result.components(separatedBy: "\n")
        var cleanedLines: [String] = []
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if trimmed == "--" || trimmed == "---" {
                if let last = cleanedLines.last, !last.hasSuffix("."), !last.hasSuffix("!"), !last.hasSuffix("?") {
                    cleanedLines[cleanedLines.count - 1] = last + "."
                }
                continue
            }
            cleanedLines.append(trimmed)
        }
        result = cleanedLines.joined(separator: "\n")

        // Normalize arrows (including MS Word " à " and macron "¯" artifacts) and comparison markers.
        result = replacing(pattern: #"(?i)\bor\s*↔"#, in: result, with: "or no change")
        result = replacing(pattern: #"↔(?=\s*[),.;:?]|$)"#, in: result, with: "no change")
        result = replacing(pattern: #"(?m)(?:^|(?<=[.,;:?!(/\-–]))\s*↔\s*"#, in: result, with: " no change in ")
        result = replacing(pattern: #"\s*↔\s*"#, in: result, with: " reversible with ")
        result = replacing(pattern: #"\s*<-+>\s*"#, in: result, with: " versus ")
        result = replacing(pattern: #"\s*-+>\s*|\s*→\s*|\s+à\s+"#, in: result, with: ", leads to, ")
        result = replacing(pattern: #"\s*←\s*"#, in: result, with: ", caused by, ")
        result = replacing(pattern: #"↑(?=\s*(?:or\b|[),.;:?]|$))"#, in: result, with: "increased")
        result = replacing(pattern: #"↓(?=\s*(?:or\b|[),.;:?]|$))"#, in: result, with: "decreased")
        result = replacing(pattern: #"↑\s*"#, in: result, with: "increased ")
        result = replacing(pattern: #"↓\s*"#, in: result, with: "decreased ")
        result = replacing(pattern: #"(?i)\bis\s+or\s+¯"#, in: result, with: "is high or low")
        result = replacing(pattern: #"(?<!\w)¯(?!\w)"#, in: result, with: "low")
        result = replacing(pattern: #"(?m)\s+--\s+"#, in: result, with: ". ")

        // Translocations such as t(9;22) or t(8;14), radioiodine 131I, and Greek symbols (IFN-γ, β2, α1).
        result = replacing(pattern: #"\bt\((\d+);(\d+)\)"#, in: result, with: "translocation $1 $2")
        result = replacing(pattern: #"\b131I\b"#, in: result, with: "iodine 131")
        result = replacing(pattern: #"\bIFN-?γ\b"#, in: result, with: "interferon gamma")
        result = replacing(pattern: #"γ"#, in: result, with: " gamma ")
        result = replacing(pattern: #"β(\d+)"#, in: result, with: "beta $1")
        result = replacing(pattern: #"β"#, in: result, with: " beta ")
        result = replacing(pattern: #"α(\d+)"#, in: result, with: "alpha $1")
        result = replacing(pattern: #"α"#, in: result, with: " alpha ")
        result = replacing(pattern: #"Δ"#, in: result, with: "delta ")

        // Percentages shorthand such as "The %s represent...".
        result = replacing(pattern: #"(?<=^|\s)%s(?=\s|[.,;:!?]|$)"#, in: result, with: "percentages")

        // Adrenal diagram combos ("#/letter", "1/A".."4/D") and exam shorthand ("2CK").
        result = replacing(pattern: #"#/letter\b"#, in: result, with: "number and letter")
        result = replacing(pattern: #"\b([1-4])/([A-D])\b"#, in: result, with: "$1 $2")
        result = replacing(pattern: #"\b2CK/3\b"#, in: result, with: "Step 2 CK or 3")
        result = replacing(pattern: #"\b2CK\b"#, in: result, with: "Step 2 CK")

        // Units, inequalities, and temperatures (run before age+sex shorthand so "96. 8F" is not misread as "8F").
        result = replacing(pattern: #">(\d+(?:\.\d+)?)\s*ms\b"#, in: result, with: "greater than $1 milliseconds")
        result = replacing(pattern: #"<(\d+(?:\.\d+)?)\s*ms\b"#, in: result, with: "less than $1 milliseconds")
        result = replacing(pattern: #">=\s*(\d+(?:\.\d+)?)"#, in: result, with: "greater than or equal to $1")
        result = replacing(pattern: #"<=\s*(\d+(?:\.\d+)?)"#, in: result, with: "less than or equal to $1")
        result = replacing(pattern: #"(?<![-=<])>\s*(\d+(?:\.\d+)?)"#, in: result, with: "greater than $1")
        result = replacing(pattern: #"(?<![-])<\s*(\d+(?:\.\d+)?)"#, in: result, with: "less than $1")
        result = replacing(pattern: #"(?<=[A-Za-z0-9])\s+>\s+(?=[A-Za-z])"#, in: result, with: " greater than ")
        result = replacing(pattern: #"(?<=[A-Za-z0-9])\s+<\s+(?=[A-Za-z])"#, in: result, with: " less than ")
        result = replacing(pattern: #"\b(\d+)\.\s+(\d+)\s*F\b"#, in: result, with: "$1.$2 degrees Fahrenheit")
        result = replacing(
            pattern: #"(?i)(fever(?:\s+of)?\s+|temp(?:erature)?(?:\s+of)?\s+)(\d{2,3}(?:\.\d+)?)\s*F\b"#,
            in: result,
            with: "$1$2 degrees Fahrenheit"
        )
        result = replacing(
            pattern: #"\b(9\d(?:\.\d+)?|10\d(?:\.\d+)?)\s*F\b"#,
            in: result,
            with: "$1 degrees Fahrenheit"
        )
        result = replacing(
            pattern: #"(?i)(less than\s+|greater than\s+|temp(?:erature)?(?:\s+of)?\s+)(\d{2}(?:\.\d+)?)\s*C\b"#,
            in: result,
            with: "$1$2 degrees Celsius"
        )

        // Age + sex shorthand such as "35F" or "72M" (only clean 2-digit/3-digit integers).
        result = replacing(pattern: #"(?<![\d.])\b([1-9]\d?)F\b"#, in: result, with: "$1 year old female")
        result = replacing(pattern: #"(?<![\d.])\b([1-9]\d?)M\b"#, in: result, with: "$1 year old male")

        // Clinical & lab units.
        result = replacing(pattern: #"\b(\d+)/000\b"#, in: result, with: "$1,000")
        result = replacing(pattern: #"\b(\d+(?:-\d+)?)k\s*/\s*mL\b"#, in: result, with: "$1 thousand per milliliter")
        result = replacing(pattern: #"\b(\d+(?:-\d+)?)k\s*/\s*uL\b"#, in: result, with: "$1 thousand per microliter")
        result = replacing(pattern: #"\b(\d+)\s*-\s*(\d+)k\b"#, in: result, with: "$1 to $2 thousand")
        result = replacing(pattern: #"\b(\d+)k\b"#, in: result, with: "$1 thousand")
        result = replacing(pattern: #"\bNR\b"#, in: result, with: "normal range")
        result = replacing(pattern: #"(?i)\bWBCs/mL\b"#, in: result, with: "white blood cells per milliliter")
        result = replacing(pattern: #"(?i)\bmg/dL/hour\b"#, in: result, with: "milligrams per deciliter per hour")
        result = replacing(pattern: #"(?i)\bmg/dL\b"#, in: result, with: "milligrams per deciliter")
        result = replacing(pattern: #"(?i)\bmEq/L\b"#, in: result, with: "milliequivalents per liter")
        result = replacing(pattern: #"(?i)\bmOsm/kg\b"#, in: result, with: "milliosmoles per kilogram")
        result = replacing(pattern: #"(?i)\bU/L\b"#, in: result, with: "units per liter")
        result = replacing(pattern: #"(?i)(\d[\d,]*)\s*/\s*uL\b"#, in: result, with: "$1 per microliter")
        result = replacing(pattern: #"(?i)(\d[\d,]*)\s*/\s*mL\b"#, in: result, with: "$1 per milliliter")
        result = replacing(pattern: #"(?i)\bRBCs/hpf\b"#, in: result, with: "red blood cells per high power field")
        result = replacing(pattern: #"\bFEV1/FVC\b"#, in: result, with: "FEV1 to FVC")
        result = replacing(pattern: #"\bV/Q\b"#, in: result, with: "ventilation perfusion")
        result = replacing(pattern: #"\bBUN/Cr\b"#, in: result, with: "BUN to creatinine")
        result = replacing(pattern: #"\bALT/AST\b"#, in: result, with: "ALT to AST")
        result = replacing(pattern: #"(?i)\bkcal/g\b"#, in: result, with: "kilocalories per gram")
        result = replacing(pattern: #"(?i)\b(\d+(?:\.\d+)?)\s*mm\s*Hg\b"#, in: result, with: "$1 millimeters of mercury")
        result = replacing(pattern: #"(?i)\bmm\s*Hg\b"#, in: result, with: "millimeters of mercury")
        result = replacing(pattern: #"(?i)\bmL/day\b"#, in: result, with: "milliliters per day")
        result = replacing(pattern: #"(?i)\bmL/hour\b"#, in: result, with: "milliliters per hour")
        result = replacing(pattern: #"\b(\d+(?:\.\d+)?)\s*mL\b"#, in: result, with: "$1 milliliters")
        result = replacing(pattern: #"(?i)\b(\d+(?:\.\d+)?)\s*cm\b"#, in: result, with: "$1 centimeters")
        result = replacing(pattern: #"(?i)\b(\d+(?:\.\d+)?)\s*mm\b"#, in: result, with: "$1 millimeters")
        result = replacing(pattern: #"(?i)\bmins\b"#, in: result, with: "minutes")

        // Common Anki / USMLE shorthand that TTS mispronounces or spells awkwardly.
        result = replacing(pattern: #"\bHY\b"#, in: result, with: "high yield")
        result = replacing(pattern: #"(?i)\baka\b"#, in: result, with: "also known as")
        result = replacing(pattern: #"\bDx\b"#, in: result, with: "diagnosis")
        result = replacing(pattern: #"\bHx\b"#, in: result, with: "history")
        result = replacing(pattern: #"\bSx\b"#, in: result, with: "symptoms")
        result = replacing(pattern: #"\bRx\b"#, in: result, with: "prescription")
        result = replacing(pattern: #"\bTx\b"#, in: result, with: "treatment")
        result = replacing(pattern: #"\bMOA\b"#, in: result, with: "mechanism of action")
        result = replacing(pattern: #"\bBP\b"#, in: result, with: "blood pressure")
        result = replacing(pattern: #"\bHR\b"#, in: result, with: "heart rate")
        result = replacing(pattern: #"\bRR\b"#, in: result, with: "respiratory rate")
        result = replacing(pattern: #"(?i)\babdo\b"#, in: result, with: "abdominal")
        result = replacing(pattern: #"\bRUQ\b"#, in: result, with: "right upper quadrant")
        result = replacing(pattern: #"\bRLQ\b"#, in: result, with: "right lower quadrant")
        result = replacing(pattern: #"\bLLQ\b"#, in: result, with: "left lower quadrant")
        result = replacing(pattern: #"\bLUQ\b"#, in: result, with: "left upper quadrant")
        result = replacing(pattern: #"\bACEi\b"#, in: result, with: "ACE inhibitor")
        result = replacing(pattern: #"(?i)\bAfib\b"#, in: result, with: "A fib")
        result = replacing(pattern: #"(?i)\bAbx\b"#, in: result, with: "antibiotics")
        result = replacing(pattern: #"(?i)\bvs\.?(?=\s|$)"#, in: result, with: "versus")
        result = replacing(pattern: #"(?i)(?<!\w)w/"#, in: result, with: "with ")
        result = replacing(pattern: #"(?i)\bs/p\b"#, in: result, with: "status post")
        result = replacing(pattern: #"(?i)\bh/o\b"#, in: result, with: "history of")
        result = replacing(pattern: #"(?i)\bc/o\b"#, in: result, with: "complaining of")
        result = replacing(pattern: #"\bQs\b"#, in: result, with: "questions")
        result = replacing(pattern: #"\bQ\b"#, in: result, with: "question")
        result = replacing(pattern: #"(?i)\bhisto\b"#, in: result, with: "histology")
        result = replacing(pattern: #"(?i)\bbicarb\b"#, in: result, with: "bicarbonate")
        result = replacing(pattern: #"\bpts\b"#, in: result, with: "patients")
        result = replacing(pattern: #"\bpt\b"#, in: result, with: "patient")
        result = replacing(pattern: #"(?i)(\d+)-yr\b"#, in: result, with: "$1 year")
        result = replacing(pattern: #"(?i)\byr\b"#, in: result, with: "year")
        result = replacing(pattern: #"(?i)(\d+)\s*-\s*(\d+)\s*year\b"#, in: result, with: "$1 to $2 year")
        result = replacing(pattern: #"(?<!\w)1°(?!\w)"#, in: result, with: "primary")
        result = replacing(pattern: #"(?<!\w)2°(?!\w)"#, in: result, with: "secondary")
        result = replacing(pattern: #"(?<!\w)3°(?!\w)"#, in: result, with: "tertiary")

        // Common electrolyte ions with + / - signs.
        result = replacing(pattern: #"(?<!\w)HCO3-(?!\w)"#, in: result, with: "bicarbonate")
        result = replacing(pattern: #"(?<!\w)PO43-(?!\w)"#, in: result, with: "phosphate")
        result = replacing(pattern: #"(?<!\w)2Cl-(?!\w)"#, in: result, with: "2 chloride")
        result = replacing(pattern: #"(?<!\w)Cl-(?!\w)"#, in: result, with: "chloride")
        result = replacing(pattern: #"(?<!\w)Ca2\+"#, in: result, with: "calcium")
        result = replacing(pattern: #"(?<!\w)Mg2\+"#, in: result, with: "magnesium")
        result = replacing(pattern: #"(?<!\w)Na\+"#, in: result, with: "sodium")
        result = replacing(pattern: #"(?<!\w)K\+"#, in: result, with: "potassium")
        result = replacing(pattern: #"(?<!\w)H\+"#, in: result, with: "hydrogen ion")

        // Murmur grades, muscle strength & frequencies like "2/6 murmur", "3/5 strength", "4/5 varices questions", "0/5 criteria", "11/10".
        result = replacing(pattern: #"\b11/10\b"#, in: result, with: "11 out of 10")
        result = replacing(
            pattern: #"(?i)\b(\d+)/(\d+)\s+(?=(?:(?:[a-z]+\s+)?(?:times|questions)|criteria|SIGECAPS|strength|of|murmur|systolic|diastolic|holosystolic|pansystolic|mid-systolic|early|late|rumbling|blowing|harsh)\b)"#,
            in: result,
            with: "$1 out of $2 "
        )

        // Blood pressure readings like "blood pressure of 150/90", "BP 180/100", "HTN >180/120", or "160/50".
        result = replacing(
            pattern: #"(?i)(blood pressure\s*(?:of|is|under|over|greater than|less than)?\s*|HTN\s*(?:of|is|greater than|less than)?\s*)(\d{2,3})\s*/\s*(\d{2,3})"#,
            in: result,
            with: "$1$2 over $3"
        )
        result = replacing(
            pattern: #"\b([12]\d{2})\s*/\s*([3-9]\d|1[0-4]\d)\b"#,
            in: result,
            with: "$1 over $2"
        )

        // Turn line breaks into smooth spoken pauses without duplicating punctuation.
        let finalLines = result
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var joined = ""
        for line in finalLines {
            if joined.isEmpty {
                joined = line
            } else {
                let endsSentence = joined.hasSuffix(".") || joined.hasSuffix("!") || joined.hasSuffix("?") || joined.hasSuffix(":") || joined.hasSuffix(";")
                joined += endsSentence ? " \(line)" : ". \(line)"
            }
        }

        // Collapse repeated spaces and fix minor punctuation artifacts (", ," or ".,").
        joined = replacing(pattern: #",\s*,"#, in: joined, with: ",")
        joined = replacing(pattern: #"\s{2,}"#, in: joined, with: " ")
        joined = replacing(pattern: #"\s+([.,;:!?])"#, in: joined, with: "$1")
        return joined.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replacing(pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}

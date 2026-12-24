import Foundation
import XCTest
@testable import FlashkrisCore

final class OpenCardAndSpeechNormalizerTests: XCTestCase {
    func testDecodesOpenCardWithoutChoicesAndDataURIImage() throws {
        let base64 = Data("fake-png-bytes".utf8).base64EncodedString()
        let json = """
        {
          "id": "genpath-001",
          "card_type": "open",
          "category_path": ["Pathology", "General Pathology", "Neoplasia"],
          "question": "8-year-old boy with a jaw lesion. Diagnosis?",
          "question_image": "data:image/png;base64,\(base64)",
          "answer": "Burkitt lymphoma.",
          "explanation": "t(8;14) --> c-MYC overexpression.",
          "tags": ["neoplasia"]
        }
        """

        let card = try JSONDecoder().decode(CardDTO.self, from: Data(json.utf8))
        XCTAssertTrue(card.isOpenCard)
        XCTAssertTrue(card.choices.isEmpty)
        XCTAssertNil(card.correctLetter)
        XCTAssertEqual(card.resolvedShortAnswer, "Burkitt lymphoma.")
        XCTAssertEqual(card.questionImageData, Data("fake-png-bytes".utf8))
    }

    func testDecodesSixChoiceCardUpToF() throws {
        let json = """
        {
          "id": "genpath-af",
          "category_path": ["Pathology", "General Pathology", "Cell Injury"],
          "question": "Which is irreversible?",
          "choices": [
            {"letter": "A", "text": "One"},
            {"letter": "B", "text": "Two"},
            {"letter": "C", "text": "Three"},
            {"letter": "D", "text": "Four"},
            {"letter": "E", "text": "Five"},
            {"letter": "F", "text": "Six"}
          ],
          "correct_letter": "F"
        }
        """

        let card = try JSONDecoder().decode(CardDTO.self, from: Data(json.utf8))
        XCTAssertFalse(card.isOpenCard)
        XCTAssertEqual(card.choices.count, 6)
        XCTAssertEqual(card.correctLetter, "F")
        XCTAssertEqual(card.correctChoice?.text, "Six")
        XCTAssertEqual(card.resolvedShortAnswer, "Six")
    }

    func testSpeechNormalizerCleansArtifactsWhileKeepingMeaning() {
        let raw = "HY for CML: t(9;22) --> fusion protein.\n--\n4/5 Qs on USMLE show blood pressure of 150/90 and histo findings w/ Ca2+ chelation."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertFalse(spoken.contains("-->"))
        XCTAssertFalse(spoken.contains("t(9;22)"))
        XCTAssertTrue(spoken.contains("high yield"))
        XCTAssertTrue(spoken.contains("translocation 9 22"))
        XCTAssertTrue(spoken.contains("leads to"))
        XCTAssertTrue(spoken.contains("questions"))
        XCTAssertTrue(spoken.contains("150 over 90"))
        XCTAssertTrue(spoken.contains("histology"))
        XCTAssertTrue(spoken.contains("with"))
        XCTAssertTrue(spoken.contains("calcium"))
    }

    func testSpeechNormalizerHandlesDegreeOrdinalsElectrolytesAndClinicalShorthand() {
        let raw = "1° vs. 2° and 3° hyperparathyroidism <--> s/p surgery, h/o CKD, c/o fatigue. Tx MOA aka Na+ K+ Mg2+ H+."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("primary"), "Expected '1°' -> 'primary', got: \(spoken)")
        XCTAssertTrue(spoken.contains("secondary"), "Expected '2°' -> 'secondary', got: \(spoken)")
        XCTAssertTrue(spoken.contains("tertiary"), "Expected '3°' -> 'tertiary', got: \(spoken)")
        XCTAssertTrue(spoken.contains("versus"))
        XCTAssertTrue(spoken.contains("status post"))
        XCTAssertTrue(spoken.contains("history of"))
        XCTAssertTrue(spoken.contains("complaining of"))
        XCTAssertTrue(spoken.contains("treatment"))
        XCTAssertTrue(spoken.contains("mechanism of action"))
        XCTAssertTrue(spoken.contains("also known as"))
        XCTAssertTrue(spoken.contains("sodium"))
        XCTAssertTrue(spoken.contains("potassium"))
        XCTAssertTrue(spoken.contains("magnesium"))
        XCTAssertTrue(spoken.contains("hydrogen ion"))
    }

    func testSpeechNormalizerHandlesCardioShorthandMurmursAndArtifacts() {
        let raw = "The %s represent O2. 60-yr-old + BP 180/100 (or 160/50) + HR 110 + 2/6 mid-systolic murmur.\nPR >200ms à Afib; Dx, Hx, Tx w/ ACEi; \u{00AD}increased 4/5 times."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertFalse(spoken.contains("\u{00AD}"))
        XCTAssertFalse(spoken.contains(" à "))
        XCTAssertTrue(spoken.contains("percentages"))
        XCTAssertTrue(spoken.contains("blood pressure 180 over 100"))
        XCTAssertTrue(spoken.contains("160 over 50"))
        XCTAssertTrue(spoken.contains("heart rate 110"))
        XCTAssertTrue(spoken.contains("2 out of 6 mid-systolic murmur"))
        XCTAssertTrue(spoken.contains("greater than 200 milliseconds"))
        XCTAssertTrue(spoken.contains("leads to"))
        XCTAssertTrue(spoken.contains("A fib"))
        XCTAssertTrue(spoken.contains("diagnosis"))
        XCTAssertTrue(spoken.contains("history"))
        XCTAssertTrue(spoken.contains("treatment"))
        XCTAssertTrue(spoken.contains("ACE inhibitor"))
        XCTAssertTrue(spoken.contains("4 out of 5 times"))
    }

    func testDecodesMultipleQuestionImagesAndNormalizesDermTTS() throws {
        let img1 = Data("img-one".utf8).base64EncodedString()
        let img2 = Data("img-two".utf8).base64EncodedString()
        let json = """
        {
          "id": "derm-multi",
          "card_type": "open",
          "category_path": ["Dermatology"],
          "question": "52-year-old woman + 3/5 strength + fever of 100.8 F. Antibodies?",
          "question_image": "data:image/jpeg;base64,\(img1)",
          "question_images": [
            "data:image/jpeg;base64,\(img1)",
            "data:image/png;base64,\(img2)"
          ],
          "answer": "Anti-Jo-1 / anti-Mi-2.",
          "explanation": "1/3 of asthma patients and HPV 16/18."
        }
        """

        let card = try JSONDecoder().decode(CardDTO.self, from: Data(json.utf8))
        XCTAssertEqual(card.allQuestionImageData.count, 2)
        XCTAssertEqual(card.questionImageData, Data("img-one".utf8))

        let spokenQ = SpeechTextNormalizer.normalize(card.question)
        XCTAssertTrue(spokenQ.contains("3 out of 5 strength"))
        XCTAssertTrue(spokenQ.contains("100.8 degrees Fahrenheit"))

        let spokenE = SpeechTextNormalizer.normalize(card.explanation ?? "")
        XCTAssertTrue(spokenE.contains("1 out of 3 of"))
        XCTAssertTrue(spokenE.contains("HPV 16/18"))
    }

    func testSpeechNormalizerHandlesEndocrineLabsUnitsIodineAndAdrenalCombos() {
        let raw = "2CK: whether plasma Na+ is or ¯ (<135 mEq/L), glucose >126 mg/dL, A1c >6.5%, >20 mins. 131I uptake, HCO3- low. #/letter combo: 1/A and 4/D."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertFalse(spoken.contains("¯"))
        XCTAssertTrue(spoken.contains("Step 2 CK"))
        XCTAssertTrue(spoken.contains("is high or low"))
        XCTAssertTrue(spoken.contains("less than 135 milliequivalents per liter"))
        XCTAssertTrue(spoken.contains("greater than 126 milligrams per deciliter"))
        XCTAssertTrue(spoken.contains("greater than 6.5%"))
        XCTAssertTrue(spoken.contains("greater than 20 minutes"))
        XCTAssertTrue(spoken.contains("iodine 131 uptake"))
        XCTAssertTrue(spoken.contains("bicarbonate"))
        XCTAssertTrue(spoken.contains("number and letter combo: 1 A and 4 D"))
    }

    func testSpeechNormalizerHandlesGastroTempsQuadrantsAgeSexAndUnits() {
        let raw = "35F + RUQ abdo pain. Temperature <36C (<96. 8F), RR >20, AST > ALT, >250 WBCs/mL, >0.5 mg/dL/hour, 6/7 SBP Qs, 0/5 criteria."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("35 year old female"))
        XCTAssertTrue(spoken.contains("right upper quadrant"))
        XCTAssertTrue(spoken.contains("abdominal pain"))
        XCTAssertTrue(spoken.contains("less than 36 degrees Celsius"))
        XCTAssertTrue(spoken.contains("less than 96.8 degrees Fahrenheit"))
        XCTAssertTrue(spoken.contains("respiratory rate greater than 20"))
        XCTAssertTrue(spoken.contains("AST greater than ALT"))
        XCTAssertTrue(spoken.contains("greater than 250 white blood cells per milliliter"))
        XCTAssertTrue(spoken.contains("greater than 0.5 milligrams per deciliter per hour"))
        XCTAssertTrue(spoken.contains("6 out of 7 SBP questions"))
        XCTAssertTrue(spoken.contains("0 out of 5 criteria"))
    }

    func testDecodesAnswerTableAndNormalizesHemeOncUnits() throws {
        let json = """
        {
          "id": "heme-table-1",
          "card_type": "open",
          "category_path": ["Heme/Onc"],
          "question": "Comment on IDA vs thalassemia.",
          "answer": "Hb and MCV: Down in both; Serum iron and Ferritin: Down in IDA, Normal in thalassemia.",
          "answer_table": {
            "headers": ["Variable", "IDA", "Thalassemia"],
            "rows": [
              ["Hb", "Down", "Down"],
              ["Ferritin", "Down", "Normal"]
            ]
          }
        }
        """

        let card = try JSONDecoder().decode(CardDTO.self, from: Data(json.utf8))
        XCTAssertEqual(card.answerTable?.headers, ["Variable", "IDA", "Thalassemia"])
        XCTAssertEqual(card.answerTable?.rows.count, 2)

        let spoken = SpeechTextNormalizer.normalize("WBCs 50,000/uL, 32,000/mL, platelets 900/000 (NR 150-450k).")
        XCTAssertTrue(spoken.contains("50,000 per microliter"))
        XCTAssertTrue(spoken.contains("32,000 per milliliter"))
        XCTAssertTrue(spoken.contains("900,000"))
        XCTAssertTrue(spoken.contains("normal range 150 to 450 thousand"))
    }

    func testSpeechNormalizerHandlesImmunoMskAndNeuroTokens() {
        let raw = "IFN-γ stimulates macrophages; β2 agonism; WBC <10k/mL; <1mm shift; 11/10 lancinating pain."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("interferon gamma"))
        XCTAssertTrue(spoken.contains("beta 2 agonism"))
        XCTAssertTrue(spoken.contains("less than 10 thousand per milliliter"))
        XCTAssertTrue(spoken.contains("less than 1 millimeters"))
        XCTAssertTrue(spoken.contains("11 out of 10 lancinating pain"))
    }

    func testSpeechNormalizerHandlesPsychPulmAndRenalTokens() {
        let raw = "5/9 SIGECAPS. COPD Tx (2CK/3)? V/Q mismatch, FEV1/FVC, 600mL, 10 mmHg. BUN/Cr, 3-4 RBCs/hpf, <400 mL/day, 800 mL/hour, <50 mL."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("5 out of 9 SIGECAPS"))
        XCTAssertTrue(spoken.contains("Step 2 CK or 3"))
        XCTAssertTrue(spoken.contains("ventilation perfusion mismatch"))
        XCTAssertTrue(spoken.contains("FEV1 to FVC"))
        XCTAssertTrue(spoken.contains("600 milliliters"))
        XCTAssertTrue(spoken.contains("10 millimeters of mercury"))
        XCTAssertTrue(spoken.contains("BUN to creatinine"))
        XCTAssertTrue(spoken.contains("3-4 red blood cells per high power field"))
        XCTAssertTrue(spoken.contains("less than 400 milliliters per day"))
        XCTAssertTrue(spoken.contains("800 milliliters per hour"))
        XCTAssertTrue(spoken.contains("less than 50 milliliters"))
    }

    func testSpeechNormalizerHandlesReproCmAndBiochemArrowsAndUnits() {
        let raw = "4 cm cyst, 1.5cm mass. ↑ infections, ↓ zinc absorption, NADH ↔ lactate, ΔF508, 7 kcal/g, ALT/AST."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("4 centimeters cyst"))
        XCTAssertTrue(spoken.contains("1.5 centimeters mass"))
        XCTAssertTrue(spoken.contains("increased infections"))
        XCTAssertTrue(spoken.contains("decreased zinc absorption"))
        XCTAssertTrue(spoken.contains("NADH reversible with lactate"))
        XCTAssertTrue(spoken.contains("delta F508"))
        XCTAssertTrue(spoken.contains("7 kilocalories per gram"))
        XCTAssertTrue(spoken.contains("ALT to AST"))
    }

    func testSpeechNormalizerHandlesHyArrowsAndOphthalOcrTokens() {
        let raw = "What are the arrows (i.e., ↑, ↓, or ↔) for Na⁺, K⁺, Ca²⁺, PO43-, 2Cl-, HCO₃⁻? ↔ ACTH, ↔ cortisol. IOP 30 mm Hg."
        let spoken = SpeechTextNormalizer.normalize(raw)

        XCTAssertTrue(spoken.contains("increased, decreased, or no change"))
        XCTAssertTrue(spoken.contains("sodium"))
        XCTAssertTrue(spoken.contains("potassium"))
        XCTAssertTrue(spoken.contains("calcium"))
        XCTAssertTrue(spoken.contains("phosphate"))
        XCTAssertTrue(spoken.contains("2 chloride"))
        XCTAssertTrue(spoken.contains("bicarbonate"))
        XCTAssertTrue(spoken.contains("no change in ACTH, no change in cortisol"))
        XCTAssertTrue(spoken.contains("30 millimeters of mercury"))
    }

    func testSpeechNormalizerAddsPauseAtOpeningDelimitersWithoutSpeakingNames() {
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("familial (erythromelalgia)"),
            "familial, erythromelalgia"
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Small bowel cells (enterocytes)."),
            "Small bowel cells, enterocytes."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Remember that \"coffin-lid\" crystals appear."),
            "Remember that, coffin-lid crystals appear."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Remember that “coffin-lid” crystals appear."),
            "Remember that, coffin-lid crystals appear."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Sulfamethoxazole [TMP-SMX] is used."),
            "Sulfamethoxazole, TMP-SMX is used."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Set {A, B} matches."),
            "Set, A, B matches."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("body habitus (\"oid\" means looks like)"),
            "body habitus, oid means looks like"
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Damaged cell(s) and branch(es) fail."),
            "Damaged cells and branches fail."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("A) \"Chocolate brown blood\" - CO poisoning"),
            "A, Chocolate brown blood - CO poisoning"
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("(2CK/3) Diagnosis?"),
            "Step 2 CK or 3 Diagnosis?"
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Triad of 1) hematuria, 2) hemoptysis, and 3) “head-itis” – i.e., sinusitis."),
            "Triad of 1, hematuria, 2, hemoptysis, and 3, head-itis – i.e. sinusitis."
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("Unclosed (i.e., IBD patient; and “treat for latent TB, “"),
            "Unclosed, i.e. IBD patient; and, treat for latent TB"
        )
        XCTAssertEqual(
            SpeechTextNormalizer.normalize("22 yr-old male. 6' 5\". 3^{rd}-gen."),
            "22 year-old male. 6 feet 5 inches. 3rd-gen."
        )
    }

    func testSpeechNormalizerMapsSpokenWordRangesBackToOriginalText() {
        let original = "HY for familial (erythromelalgia) and t(9;22) in cell(s)."
        let mapped = SpeechTextNormalizer.normalizeWithMapping(original)
        let nsSpoken = mapped.spokenText as NSString
        let nsOriginal = original as NSString

        func originalSlice(forSpoken word: String) -> String? {
            let spokenRange = nsSpoken.range(of: word)
            XCTAssertNotEqual(spokenRange.location, NSNotFound, "Missing '\(word)' in '\(mapped.spokenText)'")
            guard let origRange = mapped.originalRange(forSpokenRange: spokenRange) else { return nil }
            return nsOriginal.substring(with: origRange)
        }

        XCTAssertEqual(originalSlice(forSpoken: "high"), "HY")
        XCTAssertEqual(originalSlice(forSpoken: "yield"), "HY")
        XCTAssertEqual(originalSlice(forSpoken: "familial"), "familial")
        XCTAssertNil(originalSlice(forSpoken: ","))
        XCTAssertEqual(originalSlice(forSpoken: "erythromelalgia"), "erythromelalgia")
        XCTAssertEqual(originalSlice(forSpoken: "translocation"), "t(9;22)")
        XCTAssertEqual(originalSlice(forSpoken: "cells"), "cell(s)")
    }

    func testDecodesSingleAndMultipleAnswerImagesWithBackwardCompatibility() throws {
        let img1 = Data("ans-one".utf8).base64EncodedString()
        let img2 = Data("ans-two".utf8).base64EncodedString()

        let jsonMulti = """
        {
          "id": "ophthal-ans-1",
          "card_type": "mcq",
          "category_path": ["Ophthal"],
          "question": "Fundoscopy shows drusen.",
          "choices": [
            { "letter": "A", "text": "Glaucoma" },
            { "letter": "B", "text": "Macular degeneration" }
          ],
          "correct_letter": "B",
          "answer_image": "data:image/jpeg;base64,\(img1)",
          "answer_images": [
            "data:image/jpeg;base64,\(img1)",
            "data:image/png;base64,\(img2)"
          ]
        }
        """
        let multiCard = try JSONDecoder().decode(CardDTO.self, from: Data(jsonMulti.utf8))
        XCTAssertEqual(multiCard.allAnswerImageData, [Data("ans-one".utf8), Data("ans-two".utf8)])
        XCTAssertEqual(multiCard.answerImageData, Data("ans-one".utf8))

        let jsonSingle = """
        {
          "id": "hy-ans-1",
          "card_type": "open",
          "category_path": ["HY Arrows"],
          "question": "Vitamin D arrows?",
          "answer": "Decreased hepatic hydroxylase.",
          "answer_image": "data:image/jpeg;base64,\(img1)"
        }
        """
        let singleCard = try JSONDecoder().decode(CardDTO.self, from: Data(jsonSingle.utf8))
        XCTAssertEqual(singleCard.allAnswerImageData, [Data("ans-one".utf8)])

        let jsonNone = """
        {
          "id": "plain-1",
          "card_type": "open",
          "category_path": ["HY Arrows"],
          "question": "Plain Q?",
          "answer": "Plain A."
        }
        """
        let plainCard = try JSONDecoder().decode(CardDTO.self, from: Data(jsonNone.utf8))
        XCTAssertTrue(plainCard.allAnswerImageData.isEmpty)
        XCTAssertNil(plainCard.answerImageData)
    }
}

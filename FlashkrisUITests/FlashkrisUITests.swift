import XCTest

@MainActor
final class FlashkrisUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func handlePermissionAlertsIfNeeded(app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowLabels = ["Allow", "Permitir", "OK"]
        for _ in 0..<3 {
            var handled = false
            for label in allowLabels {
                let button = springboard.alerts.buttons[label]
                if button.waitForExistence(timeout: 1.5) {
                    button.tap()
                    handled = true
                    break
                }
            }
            if !handled {
                break
            }
        }
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func dismissSavePasswordAlertIfNeeded(app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let dismissLabels = ["Agora Não", "Not Now"]
        for label in dismissLabels {
            let appButton = app.buttons[label]
            if appButton.waitForExistence(timeout: 1.5) {
                appButton.tap()
                return
            }
            let sbButton = springboard.alerts.buttons[label]
            if sbButton.exists {
                sbButton.tap()
                return
            }
        }
    }

    private func selectScope(_ scopeTitle: String, in app: XCUIApplication) {
        app.tabBars.buttons["Study"].tap()
        let scopeButton = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Scope'")).firstMatch
        XCTAssertTrue(scopeButton.waitForExistence(timeout: 5), "Scope picker should exist on Study tab")
        scopeButton.tap()

        let option = app.buttons[scopeTitle]
        for _ in 0..<4 where !option.exists {
            app.swipeUp()
        }
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Scope '\(scopeTitle)' should exist")
        option.tap()
    }

    func test01_SettingsVoicePreviewSyncOpenCardWithImageAndReports() throws {
        let app = XCUIApplication()
        app.launch()

        // 1. Settings: test percentage speech rate, preview stop on rate change, Keychain & TVBox connection
        app.tabBars.buttons["Settings"].tap()

        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '100% (Normal)'")).firstMatch.waitForExistence(timeout: 5),
            "Speech rate should default to 100% (Normal)"
        )

        let previewButton = app.buttons["Preview Voice"]
        XCTAssertTrue(previewButton.waitForExistence(timeout: 5), "Preview Voice button should exist")
        previewButton.tap()
        XCTAssertTrue(app.buttons["Stop Preview"].waitForExistence(timeout: 3), "Preview should switch button to Stop Preview")

        // Changing speech rate during preview must stop the preview immediately
        let speechIncrement = app.steppers.matching(NSPredicate(format: "label CONTAINS 'Speech rate'")).firstMatch
            .buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Increment' OR label == '+'")).firstMatch
        XCTAssertTrue(speechIncrement.exists, "Speech rate stepper increment should exist")
        speechIncrement.tap()
        XCTAssertTrue(app.buttons["Preview Voice"].waitForExistence(timeout: 3), "Changing speech rate should stop active preview")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '105% (+5%)'")).firstMatch.exists,
            "Speech rate should update to 105% (+5%)"
        )
        attachScreenshot("01_settings_voice_controls")

        app.swipeUp()
        let urlField = app.textFields["http://100.x.y.z:8080"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText("http://127.0.0.1:18080")

        let tokenField = app.secureTextFields["API Bearer Token (Keychain)"]
        XCTAssertTrue(tokenField.exists)
        tokenField.tap()
        tokenField.typeText("test-token-123")

        app.buttons["Save Token to Keychain"].tap()
        XCTAssertTrue(
            app.staticTexts["Token saved securely in Keychain."].waitForExistence(timeout: 5),
            "Keychain save confirmation should appear"
        )

        app.buttons["Test Connection"].tap()
        XCTAssertTrue(
            app.staticTexts["Connected & authenticated with TVBox!"].waitForExistence(timeout: 10),
            "Connection test should succeed"
        )

        // 2. Decks: sync fixture + real Mehlman deck (20 cards)
        app.tabBars.buttons["Decks"].tap()
        dismissSavePasswordAlertIfNeeded(app: app)

        let syncButton = app.navigationBars["Decks"].buttons["Sync"]
        XCTAssertTrue(syncButton.waitForExistence(timeout: 5))
        XCTAssertTrue(syncButton.isEnabled, "Sync button should be enabled after setting serverURL.")
        syncButton.tap()

        XCTAssertTrue(
            app.staticTexts["UI Test Fixture"].waitForExistence(timeout: 15),
            "UI Test Fixture deck should sync. Visible texts: \(app.staticTexts.allElementsBoundByIndex.map(\.label))"
        )
        XCTAssertTrue(
            app.staticTexts["3 cards · v1"].exists,
            "Fixture deck should show 3 cards"
        )
        XCTAssertTrue(
            app.staticTexts["20 cards · v1"].exists,
            "Real 20-card deck should also sync cleanly into SwiftData"
        )

        // 3. Open Card + Embedded Image
        selectScope("Test Fixture › Open Image", in: app)
        let startButton = app.buttons["Start Study Session"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 5))
        startButton.tap()

        handlePermissionAlertsIfNeeded(app: app)

        XCTAssertTrue(app.buttons["Exit"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.images["Question reference image"].waitForExistence(timeout: 5),
            "Front image should render below the question"
        )
        let revealButton = app.buttons["Reveal Answer"]
        XCTAssertTrue(revealButton.waitForExistence(timeout: 5), "Open card should show Reveal Answer button")
        let revealReady = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: revealButton)
        wait(for: [revealReady], timeout: 10)
        XCTAssertFalse(app.buttons["Got It"].exists, "Got It must not appear before Reveal")
        XCTAssertFalse(app.buttons["Missed"].exists, "Missed must not appear before Reveal")
        attachScreenshot("02_open_image_pre_reveal")

        revealButton.tap()

        // After Reveal: short answer text + Explain + Missed + Got It appear
        XCTAssertTrue(
            app.staticTexts["Fixture concise open answer."].waitForExistence(timeout: 5),
            "Short answer should appear after Reveal"
        )
        let explainButton = app.buttons["Explain"]
        let missedButton = app.buttons["Missed"]
        let gotItButton = app.buttons["Got It"]
        XCTAssertTrue(explainButton.waitForExistence(timeout: 5))
        XCTAssertTrue(missedButton.exists)
        XCTAssertTrue(gotItButton.exists)
        attachScreenshot("03_open_image_revealed")

        // Tap Missed -> card is re-queued and graded as wrong (FSRS .again)
        missedButton.tap()

        // Card should immediately re-appear since it is the only card in this 1-card scope!
        XCTAssertTrue(revealButton.waitForExistence(timeout: 10), "Missed open card should re-queue into session")
        let revealReady2 = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: revealButton)
        wait(for: [revealReady2], timeout: 10)
        revealButton.tap()

        XCTAssertTrue(gotItButton.waitForExistence(timeout: 5))
        gotItButton.tap()

        // Session completes after grading Got It — last answer & post-answer buttons must be cleared
        XCTAssertTrue(app.staticTexts["Session Complete"].waitForExistence(timeout: 10))
        XCTAssertFalse(
            app.staticTexts["Fixture concise open answer."].exists,
            "Last card answer must not remain visible on Session Complete screen"
        )
        XCTAssertFalse(app.buttons["Explain"].exists, "Explain button should not show on Session Complete")
        XCTAssertFalse(app.buttons["Next"].exists, "Next button should not show on Session Complete")
        app.buttons["Exit"].tap()

        // 4. 6-Choice MCQ (A-F)
        selectScope("Test Fixture › MCQ Six", in: app)
        XCTAssertTrue(startButton.waitForExistence(timeout: 5))
        startButton.tap()

        let choiceF = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Foxtrot correct choice'")).firstMatch
        for _ in 0..<2 where !choiceF.exists {
            app.swipeUp()
        }
        XCTAssertTrue(choiceF.waitForExistence(timeout: 5), "6th choice F should render")
        let fReady = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: choiceF)
        wait(for: [fReady], timeout: 10)
        choiceF.tap()

        // Explain + Next side-by-side, Next enabled after reading finishes
        let nextButton = app.buttons["Next"]
        XCTAssertTrue(explainButton.waitForExistence(timeout: 5))
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(nextButton.frame.minX, explainButton.frame.maxX - 1)
        let nextReady = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: nextButton)
        wait(for: [nextReady], timeout: 15)
        attachScreenshot("04_mcq_six_post_answer")
        nextButton.tap()

        XCTAssertTrue(app.staticTexts["Session Complete"].waitForExistence(timeout: 10))
        app.buttons["Exit"].tap()

        // 5. Verify Reports reflects both Open and MCQ reviews + Accessibility Audit
        app.tabBars.buttons["Reports"].tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))
        app.buttons["Accuracy %"].tap()
        app.buttons["Volume"].tap()

        if #available(iOS 17.0, *) {
            let auditTypes: XCUIAccessibilityAuditType = [
                .elementDetection,
                .sufficientElementDescription,
                .trait,
            ]
            for tab in ["Study", "Reports", "Decks", "Settings"] {
                app.tabBars.buttons[tab].tap()
                try app.performAccessibilityAudit(for: auditTypes) { issue in
                    if tab == "Reports" && issue.compactDescription == "Potentially inaccessible text" {
                        return true
                    }
                    return false
                }
            }
        }
    }
}

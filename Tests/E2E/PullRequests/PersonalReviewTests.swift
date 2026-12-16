import XCTest

final class PersonalReviewTests: TruGitUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        try repository.git("remote", "add", "origin", "https://github.com/example/review.git")
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PullRequest", withExtension: "json"))
        app.launchEnvironment["TRUGIT_PULL_FIXTURE"] = fixture.path
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = repository.root.lastPathComponent
    }

    func testThemeChangesPreserveReviewProgressAndPatch() {
        openReview(at: 100)
        clickVisible(app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
        for name in themeNames.dropFirst() + ["Sequoia Obsidian"] {
            switchTheme(to: name)
            expectText("1 of 3 reviewed")
            expectText("Sources/Bravo.swift")
            expectText("struct Bravo {}")
            captureTheme("Review " + name)
        }
    }

    func testNextUnreviewedAt125PercentSavesCurrentFileAndPreviousPreservesMarks() throws {
        openReview()
        expectText("0 of 3 reviewed")
        XCTAssertFalse(app.checkBoxes["Reviewed"].exists)
        try selectBravo()
        try clickRenderedLabel("Next unreviewed", whenReady: app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
        expectText("Sources/Charlie.swift")

        clickVisible(app.buttons["Previous"])
        expectText("Sources/Bravo.swift")
        expectText("1 of 3 reviewed")

        app.terminate()
        openReview()
        expectText("1 of 3 reviewed")
        try selectBravo()
        let reviewed = app.buttons["Sources/Bravo.swift"]
        XCTAssertEqual(reviewed.value as? String, "Added, Reviewed")
        reviewed.rightClick()
        clickVisible(appMenuItems["Mark as unreviewed"])
        expectText("0 of 3 reviewed")
    }

    func testFinishReviewMarksTheLastFileAndCanGoBackAfterWrapping() {
        openReview(at: 100)
        expectText("0 of 3 reviewed")
        XCTAssertFalse(app.buttons["Previous"].exists)

        clickVisible(app.buttons["Sources/Charlie.swift"])
        clickVisible(app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
        expectText("Sources/Alpha.swift")
        clickVisible(app.buttons["Previous"])
        expectText("Sources/Charlie.swift")
        expectText("1 of 3 reviewed")

        clickVisible(app.buttons["Next unreviewed"])
        expectText("Sources/Alpha.swift")
        expectText("1 of 3 reviewed")
        clickVisible(app.buttons["Next unreviewed"])
        expectText("Sources/Bravo.swift")
        expectText("2 of 3 reviewed")
        clickVisible(app.buttons["Finish review"])
        expectText("3 of 3 reviewed")
        expectText("Sources/Bravo.swift")
        XCTAssertFalse(app.buttons["Next unreviewed"].exists)
        XCTAssertFalse(app.buttons["Finish review"].exists)
        clickVisible(app.buttons["Previous"])
        expectText("Sources/Alpha.swift")
        expectText("3 of 3 reviewed")
    }

    func testReviewAt75Percent() throws { try verifyReview(at: 75) }
    func testReviewAt100Percent() throws { try verifyReview(at: 100) }
    func testReviewAt150Percent() throws { try verifyReview(at: 150) }
    func testReviewAt175Percent() throws { try verifyReview(at: 175) }

    func testLargeFileListSearchesOldNamesAndFiltersReviewedFiles() throws {
        let source = try XCTUnwrap(app.launchEnvironment["TRUGIT_PULL_FIXTURE"])
        var response = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: source))) as? [String: Any])
        var files = try XCTUnwrap(response["files"] as? [[String: Any]])
        let template = try XCTUnwrap(files.last)
        let generated = (1...25).map { index in
            var file = template
            file["filename"] = "Generated/Output\(index).swift"
            return file
        }
        var renamed = template
        renamed["filename"] = "Services/InvoiceService.swift"
        renamed["previous_filename"] = "Legacy/Invoice.swift"
        renamed["status"] = "renamed"
        renamed["patch"] = "@@ -0,0 +1 @@\n+struct InvoiceService {}"
        files.append(contentsOf: generated)
        files.append(renamed)
        response["files"] = files
        let fixture = repository.root.appendingPathComponent(".git/pull.json")
        try JSONSerialization.data(withJSONObject: response).write(to: fixture)
        app.launchEnvironment["TRUGIT_PULL_FIXTURE"] = fixture.path
        app.launchArguments += ["-appTheme", "sonoma-daylight"]

        openReview(at: 100)
        let generatedFolder = app.buttons["Generated"]
        XCTAssertTrue(generatedFolder.waitForExistence(timeout: 8))
        XCTAssertTrue((generatedFolder.value as? String)?.hasPrefix("Collapsed") == true)
        let generatedFile = app.buttons["Generated/Output1.swift"]
        XCTAssertFalse(generatedFile.exists)
        clickVisible(generatedFolder)
        XCTAssertTrue(generatedFile.waitForExistence(timeout: 5))
        clickVisible(generatedFolder)
        XCTAssertFalse(generatedFile.exists)

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Sonoma Daylight changed-file review"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let search = app.textFields["Find a file"]
        enter("Legacy/Invoice.swift", in: search)
        clickVisible(app.buttons["Services/InvoiceService.swift"])
        expectText("From Legacy/Invoice.swift")
        expectText("New line 1")
        clickVisible(app.buttons["Next unreviewed"])
        clickVisible(app.radioButtons["Remaining"])
        enter("Legacy/Invoice.swift", in: search)
        expectText("No matching files")
        expectText("1 of 29 reviewed")
    }

    func testPullRequestSidebarRetractsFromFullListAndRestoresSelectedFile() throws {
        openReview(at: 100)
        clickVisible(app.buttons["Sources/Bravo.swift"])
        expectText("struct Bravo {}")
        let code = app.staticTexts["struct Bravo {}"].firstMatch
        let splitStart = code.frame.minX
        clickVisible(app.buttons["Expand pull request list"])
        expectText("Author")
        clickVisible(app.buttons["Hide PR List"])
        XCTAssertTrue(app.buttons["Show PR List"].waitForExistence(timeout: 5))
        expectText("struct Bravo {}")
        XCTAssertFalse(app.buttons["pull-request-42"].exists)
        XCTAssertFalse(app.textFields["Search pull requests"].exists)
        XCTAssertLessThan(code.frame.minX, splitStart)

        clickVisible(app.buttons["Show PR List"])
        XCTAssertTrue(app.buttons["pull-request-42"].waitForExistence(timeout: 5))
        expectText("struct Bravo {}")
        clickVisible(app.buttons["Back to graph"])
        XCTAssertTrue(app.buttons["Hide Sidebar"].exists)
    }

    func testDraggingPRDividerPastMinimumCollapsesAndKeepsWidthAt125Percent() {
        launch(at: 125)
        openPullRequestsWithList()
        expectText("New lines 24–30")

        let divider = app.descendants(matching: .any).matching(identifier: "Pull request inbox width").firstMatch
        XCTAssertTrue(divider.waitForExistence(timeout: 5))
        let originalX = divider.frame.midX
        let handle = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handle.click(forDuration: 0.15, thenDragTo: handle.withOffset(CGVector(dx: 38, dy: 0)))
        let resizedX = divider.frame.midX
        XCTAssertEqual(resizedX - originalX, 38, accuracy: 3)

        let left = app.windows.firstMatch.frame.minX + 75
        handle.click(forDuration: 0.15, thenDragTo: handle.withOffset(CGVector(dx: left - resizedX, dy: 0)))
        let showList = app.buttons["Show PR List"]
        XCTAssertTrue(showList.waitForExistence(timeout: 5))
        XCTAssertFalse(divider.exists)
        XCTAssertFalse(app.buttons["pull-request-42"].exists)
        expectText("New lines 24–30")

        clickVisible(showList)
        XCTAssertTrue(divider.waitForExistence(timeout: 5))
        XCTAssertEqual(divider.frame.midX, resizedX, accuracy: 3)
        expectText("New lines 24–30")
    }

    private func verifyReview(at zoom: Int) throws {
        openReview(at: zoom)
        if app.buttons["Sources/Bravo.swift"].exists {
            try selectBravo()
        } else {
            clickVisible(app.buttons["Browse files"])
            clickVisible(app.buttons["Sources/Bravo.swift"])
            expectText("Sources/Bravo.swift")
        }
        let next = app.buttons["Next unreviewed"]
        if next.frame.maxX > app.windows.firstMatch.frame.maxX {
            // The workspace deliberately scrolls horizontally above its minimum logical width.
            app.scrollViews.firstMatch.scroll(byDeltaX: -600, deltaY: 0)
        }
        // OCR can join the two words when the neighboring button is in the crop.
        try clickRenderedLabel("unreviewed", whenReady: next)
        expectText("1 of 3 reviewed")
        expectText("Sources/Charlie.swift")
        clickVisible(app.buttons["Previous"])
        expectText("Sources/Bravo.swift")
        expectText("1 of 3 reviewed")
    }

    private func openReview(at zoom: Int = 125) {
        launch(at: zoom)
        openPullRequestsWithList()
        expectText("Review navigation")
        // With a narrow workspace, hide the inbox to expose the file navigator.
        if zoom == 125 && !app.buttons["Sources/Bravo.swift"].waitForExistence(timeout: 2) {
            clickVisible(app.buttons["Hide PR List"])
        }
    }

    private func selectBravo() throws {
        // The leading B can blend with the document icon at small sizes. The unique
        // suffix still lands inside the painted filename; verify the full selected path.
        try clickRenderedLabel("ravo", whenReady: app.buttons["Sources/Bravo.swift"])
        expectText("Sources/Bravo.swift")
    }
}

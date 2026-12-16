import AppKit
import XCTest

final class HistoryTests: TruGitUITestCase {
    func testBranchMenuSurvivesScrollAtSource() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        app.launchEnvironment["TRUGIT_TEST_PASTEBOARD"] = board.name.rawValue
        try repository.git("branch", "topic")
        try repository.git("commit", "--allow-empty", "-m", "Main tip")
        let hidden = "release-branch-behind-the-overflow"
        try repository.git("branch", hidden)
        app.launchArguments += ["-historyBranchTagWidth", "150"]
        launch(at: 125)
        let table = app.tables["Commit history"]
        func checkMenu(_ branch: XCUIElement, name: String) {
            let copy = appMenuItems["Copy Branch Name"]
            XCTAssertTrue(branch.waitForExistence(timeout: 5))
            // Send the scroll to the original label, just left of the new panel.
            branch.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).rightClick()
            XCTAssertTrue(copy.waitForExistence(timeout: 3))
            branch.scroll(byDeltaX: 0, deltaY: 1)
            XCTAssertTrue(copy.exists)
            clickVisible(copy)
            XCTAssertEqual(board.string(forType: .string), name)
            XCTAssertTrue(copy.waitForNonExistence(timeout: 3))
            board.clearContents()
        }
        checkMenu(table.buttons["topic, Local"], name: "topic")
        checkMenu(app.buttons["topic, Local"].firstMatch, name: "topic")

        let node = table.buttons["main, checked-out local branch"]
        let divider = app.splitters["Branch / Tag column width"]
        table.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: divider.frame.maxX + 20 - table.frame.minX, dy: node.frame.midY - table.frame.minY
        )).hover()
        let matches = app.buttons.matching(identifier: hidden + ", Local")
        let expanded = matches.element(boundBy: 1)
        XCTAssertTrue(expanded.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(expanded.frame.minX, divider.frame.maxX)
        checkMenu(expanded, name: hidden)
        expectGit("main", ["branch", "--show-current"])
    }

    func testGraphCopiesBranchAndTagNames() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        app.launchEnvironment["TRUGIT_TEST_PASTEBOARD"] = board.name.rawValue
        app.launchArguments += ["-historyBranchTagWidth", "320"]
        let remote = repository.root.appendingPathComponent(".git/release-fixture.git")
        try repository.git("init", "--bare", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        try repository.git("tag", "-a", "v1.2.3", "-m", "Release")
        try repository.git("push", "origin", "HEAD:refs/heads/shipstack/releases/v1.2.3")
        try repository.git("commit", "--allow-empty", "-m", "Shared tip")
        try repository.git("branch", "feature/nested")
        launch()

        let table = app.tables["Commit history"]
        func copy(_ label: String, _ command: String, expected: String) {
            let badge = table.buttons[label]
            XCTAssertTrue(badge.waitForExistence(timeout: 5))
            badge.rightClick()
            clickVisible(appMenuItems[command])
            XCTAssertEqual(board.string(forType: .string), expected)
        }
        copy("main, checked-out local branch", "Copy Branch Name", expected: "main")
        copy("v1.2.3, Tag", "Copy Tag Name", expected: "v1.2.3")
        let remoteName = "origin/shipstack/releases/v1.2.3"
        copy(remoteName + ", Remote", "Copy Branch Name", expected: remoteName)

        let row = table.tableRows.containing(.staticText, identifier: "Shared tip").firstMatch
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).rightClick()
        clickVisible(appMenuItems["Copy Branch Name"])
        clickVisible(appMenuItems["feature/nested"])
        XCTAssertEqual(board.string(forType: .string), "feature/nested")
        expectGit("main", ["branch", "--show-current"])
    }

    func testGraphMenuHoverKeepsRowsStationary() throws {
        for index in 1...16 { try repository.git("branch", "topic-\(index)") }
        launch(at: 125)
        let row = app.tables["Commit history"].tableRows.containing(.staticText, identifier: "Baseline").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).rightClick()
        let first = appMenuItems["Create Tag Here…"]
        let reset = appMenuItems["Reset “main” to this commit…"]
        XCTAssertTrue(reset.waitForExistence(timeout: 3))
        let start = reset.frame
        let center = CGVector(dx: 0.5, dy: 0.5)
        reset.coordinate(withNormalizedOffset: center).hover()
        first.coordinate(withNormalizedOffset: center).hover()
        XCTAssertEqual(reset.frame, start)
        reset.scroll(byDeltaX: 0, deltaY: -15)
        reset.coordinate(withNormalizedOffset: center).hover()
        let scrolled = reset.frame
        XCTAssertLessThan(scrolled.minY, start.minY)
        let target = reset.coordinate(withNormalizedOffset: center)
        target.withOffset(CGVector(dx: 0, dy: first.frame.maxY - 4 - scrolled.midY)).hover()
        XCTAssertEqual(reset.frame, scrolled)
        // Keyboard navigation should still reveal the clipped row.
        app.typeKey(.home, modifierFlags: [])
        XCTAssertEqual(reset.frame, start)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testScrollingLoadsOlderCommitsAndKeepsSelection() throws {
        for number in 1...205 {
            try repository.git("commit", "--allow-empty", "-qm", "Revision \(number)")
        }
        let head = try repository.git("rev-parse", "HEAD")
        launch()
        let table = app.tables["Commit history"]
        XCTAssertTrue(table.staticTexts["Revision 205"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(table.tableRows.count, 200)
        table.scroll(byDeltaX: 0, deltaY: -10_000)
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            table.tableRows.count == 206
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 8), .completed)
        table.scroll(byDeltaX: 0, deltaY: -500)
        XCTAssertTrue(table.staticTexts["Baseline"].firstMatch.waitForExistence(timeout: 5))
        expectText("commit:  " + String(head.prefix(7)))
    }

    func testResetHistoryLayoutRestoresPaneWidths() throws {
        try repository.git("branch", "release")
        try repository.git("branch", "development")
        try repository.git("switch", "-c", "feature/audit")
        try FileManager.default.createDirectory(at: repository.root.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try repository.write("docs/design.md", "Review branch activity\n")
        try repository.write("docs/example.json", "{}\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Document branch activity in the audit view")
        try repository.git("commit", "--allow-empty", "-m", "Review the audit checklist")
        launch()
        let sidebar = app.splitters["Sidebar width"]
        let graph = app.splitters["Graph column width"]
        XCTAssertTrue(graph.waitForExistence(timeout: 5))
        let handle = sidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handle.click(forDuration: 0.15, thenDragTo: handle.withOffset(CGVector(dx: 40, dy: 0)))
        graph.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: -25, dy: 0)).rightClick()
        clickVisible(appMenuItems["Reset History Layout"])
        XCTAssertEqual((sidebar.value as? NSNumber)?.intValue, 228)
        XCTAssertEqual((graph.value as? NSNumber)?.intValue, 76)
        clickVisible(app.tables["Commit history"].staticTexts["Document branch activity in the audit view"].firstMatch)
        expectText("2 additions")
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Default history layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testHistoryFitsSavedColumnsAndShowsLineCountsAt125Percent() throws {
        try repository.write("notes.md", "old\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Draft notes")
        try repository.write("notes.md", "new\nsummary\n")
        try FileManager.default.createDirectory(at: repository.root.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try repository.write("docs/guide.md", "overview\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Publish notes")
        try repository.git("branch", "release")
        try repository.git("commit", "--allow-empty", "-m", "Next revision")

        app.launchArguments += ["-repositorySidebarWidth", "212", "-historyInspectorWidth", "258",
                                "-historyBranchTagWidth", "162", "-historyGraphWidth", "96",
                                "-historyCommitMessageWidth", "0", "-historyAuthorWidth", "94",
                                "-historyCommitDateWidth", "96"]
        launch(at: 125)
        clickVisible(app.tables["Commit history"].staticTexts["Publish notes"].firstMatch)
        let date = app.splitters["Commit date / time column width"]
        let inspector = app.splitters["Inspector width"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertEqual(date.frame.maxX, inspector.frame.minX, accuracy: 2)
        expectText("3 additions")
        expectText("1 deletion")
        // The previous session may have left the inspector in Tree mode.
        clickVisible(app.buttons["Path"])
        let guide = app.buttons["Quick Look docs/guide.md"]
        XCTAssertTrue(guide.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "History with saved columns at 125 percent"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        clickVisible(app.buttons["Tree"])
        XCTAssertTrue(app.buttons["Expand All"].waitForExistence(timeout: 5))
        XCTAssertFalse(guide.exists)
        clickVisible(app.buttons["Path"])
        XCTAssertTrue(guide.waitForExistence(timeout: 5))
    }

    func testReferenceHoverOnlyShowsLabelsMissingFromTheRow() throws {
        try repository.git("tag", "v1.2.3")
        try repository.git("tag", "zzz-secondary-release")
        app.launchArguments += ["-historyBranchTagWidth", "190"]
        launch()

        let table = app.tables["Commit history"]
        let inline = table.buttons["v1.2.3, Tag"]
        XCTAssertTrue(inline.waitForExistence(timeout: 5))
        XCTAssertTrue(table.buttons["Show 1 more labels"].exists)
        let hidden = app.buttons.matching(identifier: "zzz-secondary-release, Tag")
        let hiddenCopies = hidden.count
        let visible = app.buttons.matching(identifier: "v1.2.3, Tag")
        let inlineCopies = visible.count

        inline.hover()
        let noPreview = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in hidden.count > hiddenCopies }, object: nil)
        noPreview.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [noPreview], timeout: 0.5), .completed)

        let references = app.splitters["Branch / Tag column width"]
        table.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: references.frame.maxX + 16 - table.frame.minX, dy: inline.frame.midY - table.frame.minY
        )).hover()
        let preview = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in hidden.count > hiddenCopies }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [preview], timeout: 5), .completed)
        XCTAssertEqual(visible.count, inlineCopies)
    }

    func testBranchIconsKeepTheirGapWhenTheNameTruncates() throws {
        let remote = repository.root.appendingPathComponent(".git/label-fixture.git")
        try repository.git("init", "--bare", "-b", "main", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        try repository.git("push", "-u", "origin", "main")
        let branch = "feature/mobile-production-feedback"
        try repository.git("switch", "-c", branch)
        try repository.git("commit", "--allow-empty", "-m", "Review mobile feedback")
        try repository.git("push", "-u", "origin", branch)
        app.launchArguments += ["-historyBranchTagWidth", "164"]
        launch(at: 125)

        let table = app.tables["Commit history"]
        let head = table.buttons[branch + ", checked-out local branch"]
        let upstream = table.buttons["origin/" + branch + ", Remote"]
        XCTAssertTrue(upstream.waitForExistence(timeout: 5))
        XCTAssertEqual(upstream.frame.minX - head.frame.maxX, 7.5, accuracy: 1)
        XCTAssertLessThan(upstream.frame.maxX, app.splitters["Branch / Tag column width"].frame.midX)
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Branch icon spacing at 125 percent"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testGeneratedReleaseBranchSharesItsMatchingTagLabel() throws {
        let remote = repository.root.appendingPathComponent(".git/release-fixture.git")
        try repository.git("init", "--bare", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        try repository.git("tag", "v1.2.3")
        try repository.git("tag", "v1.2.4")
        try repository.git("push", "origin", "HEAD:refs/heads/shipstack/releases/v1.2.3")
        try repository.git("commit", "--allow-empty", "-m", "Later release branch")
        try repository.git("push", "origin", "HEAD:refs/heads/shipstack/releases/v1.2.4")
        app.launchArguments += ["-historyBranchTagWidth", "320"]
        launch()

        let table = app.tables["Commit history"]
        let tag = table.buttons["v1.2.3, Tag"]
        let companion = table.buttons["origin/shipstack/releases/v1.2.3, Remote"]
        let differentTip = table.buttons["origin/shipstack/releases/v1.2.4, Remote"]
        XCTAssertTrue(companion.waitForExistence(timeout: 5))
        XCTAssertTrue(tag.exists)
        XCTAssertEqual(tag.frame.midY, companion.frame.midY, accuracy: 1)
        XCTAssertEqual(companion.frame.minX - tag.frame.maxX, 6, accuracy: 1)
        XCTAssertTrue(differentTip.exists)
        XCTAssertLessThan(differentTip.frame.midY, table.buttons["v1.2.4, Tag"].frame.midY)
        clickVisible(companion)
        expectText("commit:  " + String(try repository.git("rev-parse", "v1.2.3").prefix(7)))

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Compact branch and release labels"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testLargeStashPagesFilesAndBoundsDiffPreview() throws {
        for index in 0..<4_200 {
            try repository.write(String(format: "file-%05d.txt", index), "Small stashed change")
        }
        let largePath = "oversized.txt"
        try repository.write(largePath, String(repeating: "large line\n", count: 300_000))
        try repository.git("stash", "push", "-u", "-m", "Large stash")

        launch()
        let table = app.tables["Commit history"]
        clickVisible(table.buttons["Stash: Large stash"])
        let filter = app.textFields["Filter stash files"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        clickVisible(app.buttons["Next"])
        XCTAssertTrue(app.buttons["file-00150.txt"].waitForExistence(timeout: 5))
        enter(largePath, in: filter)
        clickVisible(app.buttons[largePath])
        expectText("Diff Preview Too Large")

        clickVisible(app.buttons["Back to changed files"])
        enter("file-04199.txt", in: filter)
        clickVisible(app.buttons["file-04199.txt"])
        expectText("Small stashed change")
        XCTAssertFalse(try repository.git("stash", "list").isEmpty)
    }

    func testStashGraphContextMenuAndHorizontalScrolling() throws {
        let base = try repository.git("rev-parse", "HEAD")
        let tree = try repository.git("rev-parse", "HEAD^{tree}")
        let parents = try (1...8).map { index in
            try repository.git("commit-tree", tree, "-p", base, "-m", "Side \(index)")
        }
        let merge = try repository.runGit(["commit-tree", tree, "-m", "Merge base"] + parents.flatMap { ["-p", $0] })
        try repository.git("update-ref", "refs/heads/main", merge)
        try repository.write("stash.txt", "Stashed changes")
        try repository.git("stash", "push", "-u", "-m", "Saved on merge")
        app.launchArguments += ["-historyGraphWidth", "54"]
        launch()

        let table = app.tables["Commit history"]
        let stash = table.buttons["Stash: Saved on merge"]
        XCTAssertTrue(stash.waitForExistence(timeout: 5))

        let heading = app.splitters["Commit message column width"]
        let messageX = heading.frame.midX
        let scrollbar = app.scrollBars["Scroll graph horizontally"]
        XCTAssertTrue(scrollbar.waitForExistence(timeout: 5))
        scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5)).click()
        let offset = try XCTUnwrap((scrollbar.value as? NSNumber)?.doubleValue)
        XCTAssertGreaterThan(offset, 0)
        XCTAssertEqual(heading.frame.midX, messageX, accuracy: 1)

        stash.rightClick()
        XCTAssertTrue(appMenuItems["Apply Stash"].exists)
        XCTAssertTrue(appMenuItems["Pop Stash"].exists)
        clickVisible(appMenuItems["Delete Stash…"])
        clickVisible(app.buttons["Cancel"])
        XCTAssertEqual(try repository.git("stash", "list", "--format=%gd"), "stash@{0}")
    }

    func testSelectStashesFromHistoryAndSidebar() throws {
        let namedTitle = "Login spacing: mobile"
        let unnamedTitle = "WIP · main"
        try repository.write("named-stash.txt", "named changes")
        try repository.git("stash", "push", "-u", "-m", namedTitle)
        try repository.write("other-stash.txt", "another change")
        try repository.git("stash", "push", "-u", "-m", "Alternate layout")
        try repository.git("commit", "--allow-empty", "-m", "Second stash base")
        try repository.write("unnamed-stash.txt", "unnamed changes")
        try repository.git("stash", "push", "-u")
        try repository.git("commit", "--allow-empty", "-m", "Current tip")
        try repository.write("working.txt", "working tree changes")

        launch()
        let table = app.tables["Commit history"]
        let baseline = table.tableRows.containing(.staticText, identifier: "Baseline").firstMatch
        let secondBase = table.tableRows.containing(.staticText, identifier: "Second stash base").firstMatch
        let grouped = baseline.buttons["2 stashes on this commit"]
        let unnamed = secondBase.buttons["Stash: " + unnamedTitle]
        clickVisible(grouped)
        expectText("Stashes on this commit")
        let picker = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picker.name = "Grouped stashes at their base commit"
        picker.lifetime = .keepAlways
        add(picker)
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", namedTitle + ", ")).firstMatch
        clickVisible(entry)
        XCTAssertTrue(app.buttons["named-stash.txt"].waitForExistence(timeout: 5))
        XCTAssertEqual(grouped.value as? String, "Selected")
        XCTAssertLessThan(table.staticTexts["Current tip"].frame.minY, grouped.frame.minY)

        let section = app.buttons["Stashes, 3"]
        if section.value as? String == "Collapsed" { clickVisible(section) }
        clickVisible(app.buttons[unnamedTitle])
        XCTAssertTrue(app.buttons["unnamed-stash.txt"].waitForExistence(timeout: 5))
        XCTAssertEqual(unnamed.value as? String, "Selected")

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Stash badges beside their base commits"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        clickVisible(table.staticTexts["Current tip"])
        expectText("commit:  " + String(try repository.git("rev-parse", "HEAD").prefix(7)))
        XCTAssertEqual(try repository.git("status", "--porcelain"), "?? working.txt")
    }

    func testRevealStashBaseLoadsOlderHistoryAndKeepsStashOpen() throws {
        try repository.write("older-stash.txt", "Saved against older history")
        try repository.git("stash", "push", "-u", "-m", "Older stash")
        for index in 1...202 {
            try repository.git("commit", "--allow-empty", "-m", "Newer commit \(index)")
        }

        launch()
        let table = app.tables["Commit history"]
        let badge = table.buttons["Stash: Older stash"]
        XCTAssertFalse(badge.exists)
        let section = app.buttons["Stashes, 1"]
        if section.value as? String == "Collapsed" { clickVisible(section) }
        clickVisible(app.buttons["Older stash"])
        XCTAssertTrue(app.buttons["older-stash.txt"].waitForExistence(timeout: 5))
        clickVisible(app.buttons["Reveal Base Commit"])

        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in badge.exists && badge.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 12), .completed)
        XCTAssertEqual(badge.value as? String, "Selected")
        XCTAssertTrue(app.buttons["older-stash.txt"].exists)
    }

    func testPinnedBranchesPrioritizeTipsAndPersistWithSidebarSort() throws {
        for branch in ["alpha", "middle", "zulu"] {
            try repository.git("switch", "-c", branch, "main")
            try repository.git("commit", "--allow-empty", "-m", branch.capitalized + " tip")
        }
        try repository.git("switch", "main")
        try repository.git("merge", "--no-ff", "-m", "Merged zulu", "zulu")

        launch()
        let table = app.tables["Commit history"]
        let merge = table.staticTexts.matching(NSPredicate(format: "value CONTAINS %@", "Merged zulu")).firstMatch
        let zulu = table.staticTexts["Zulu tip"].firstMatch
        let alpha = table.staticTexts["Alpha tip"].firstMatch
        let middle = table.staticTexts["Middle tip"].firstMatch
        let manage = app.buttons["Manage pinned branches"]
        let zuluChip = app.buttons["Show pinned branch zulu in graph"]
        let alphaChip = app.buttons["Show pinned branch alpha in graph"]
        let pinnedSidebar = app.buttons["Pinned Branches, 2"]

        clickVisible(manage)
        clickVisible(app.buttons["Pin zulu"])
        XCTAssertTrue(app.buttons["Unpin zulu"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])

        let alphaSidebar = app.buttons["alpha, Local"].firstMatch
        XCTAssertTrue(alphaSidebar.waitForExistence(timeout: 10))
        alphaSidebar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
        clickVisible(appMenuItems["Pin Branch"])
        XCTAssertTrue(zuluChip.waitForExistence(timeout: 5))
        XCTAssertTrue(alphaChip.waitForExistence(timeout: 5))
        XCTAssertTrue(pinnedSidebar.waitForExistence(timeout: 5))
        clickVisible(alphaChip)
        expectText("commit:  " + String(try repository.git("rev-parse", "alpha").prefix(7)))
        XCTAssertLessThan(merge.frame.minY, zulu.frame.minY)
        XCTAssertLessThan(zulu.frame.minY, alpha.frame.minY)
        XCTAssertLessThan(alpha.frame.minY, middle.frame.minY)

        let sort = app.descendants(matching: .any).matching(identifier: "Sort branches").firstMatch
        let zuluSidebar = app.buttons["zulu, Local"].firstMatch
        clickVisible(sort)
        clickVisible(appMenuItems["Name A–Z"])
        XCTAssertLessThan(alphaSidebar.frame.minY, zuluSidebar.frame.minY)
        clickVisible(sort)
        clickVisible(appMenuItems["Name Z–A"])
        XCTAssertLessThan(zuluSidebar.frame.minY, alphaSidebar.frame.minY)
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Pinned branches in the sidebar and graph"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        app.terminate()
        launch()
        XCTAssertTrue(pinnedSidebar.waitForExistence(timeout: 5))
        XCTAssertTrue(zuluChip.exists)
        XCTAssertTrue(alphaChip.exists)
        XCTAssertLessThan(zuluSidebar.frame.minY, alphaSidebar.frame.minY)
        clickVisible(app.buttons["Unpin zulu"])
        XCTAssertTrue(app.buttons["Pinned Branches, 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(zuluChip.exists)
        XCTAssertTrue(alphaChip.exists)
        XCTAssertEqual(try repository.git("branch", "--show-current"), "main")
        XCTAssertEqual(try repository.git("status", "--porcelain"), "")

        clickVisible(sort)
        clickVisible(appMenuItems["Name A–Z"])
    }

    func testDevinAuthorsAppearInCommitGraphAndInspector() throws {
        for (author, subject) in [("Devin AI", "Devin display-name commit"),
                                  ("dev-ai-integration[bot]", "Devin bot-login commit")] {
            try repository.git("-c", "user.name=\(author)", "commit", "--allow-empty", "-m", subject)
        }
        launch()
        expectText("Devin display-name commit")
        expectText("Devin bot-login commit")
        clickVisible(app.buttons["main, checked-out local branch"].firstMatch)
        expectText("commit:  " + String(try repository.git("rev-parse", "HEAD").prefix(7)))

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Devin aliases in commit graph and inspector"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testAvatarAssignmentsPersistForUserAndAgent() throws {
        try repository.git("config", "user.name", "Drew Atkison")
        for name in ["Drew Atkison", "Devin", "Copilot", "Codex", "github-actions[bot]"] {
            try repository.git("-c", "user.name=" + name, "commit", "--allow-empty", "-m", "By " + name)
        }
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "Jdrew001"
        launch()
        let toolbar = app.buttons["Customize Avatar & Theme"]
        clickVisible(toolbar)
        XCTAssertTrue(app.buttons["Themes & Avatars"].isSelected)
        let person = app.buttons["Drew (You)"]
        XCTAssertTrue(person.waitForExistence(timeout: 6))
        let original = try XCTUnwrap(person.value as? String)
        captureTheme("Theme and avatar settings")
        let alternate = original == "Snowy Owl" ? "Swift Fox" : "Snowy Owl"
        clickVisible(app.buttons[alternate])
        XCTAssertTrue(app.buttons[alternate].isSelected)
        clickVisible(app.buttons["Devin"])
        let agent = app.buttons["Devin"]
        let previousAgentIcon = try XCTUnwrap(agent.value as? String)
        let replacement = previousAgentIcon == "Red Panda" ? "Swift Fox" : "Red Panda"
        clickVisible(app.buttons[replacement])
        XCTAssertEqual(agent.value as? String, replacement)
        XCTAssertEqual(person.value as? String, alternate)
        captureTheme("Agent avatar selection")
        clickVisible(app.buttons["Done"])
        XCTAssertEqual(toolbar.value as? String, alternate)
        app.terminate()
        launch()
        XCTAssertEqual(toolbar.value as? String, alternate)
        clickVisible(toolbar)
        clickVisible(app.buttons[original])
        clickVisible(agent)
        XCTAssertEqual(agent.value as? String, replacement)
        let originalAgent = app.buttons[previousAgentIcon]
        if !originalAgent.isHittable {
            app.buttons["Swift Fox"].scroll(byDeltaX: 0, deltaY: -250)
        }
        clickVisible(originalAgent)
        captureTheme("Full avatar collection")
        clickVisible(app.buttons["Done"])
        XCTAssertEqual(toolbar.value as? String, original)
        captureTheme("Prototype avatars in history")
    }

    func testDefaultAuthorAvatarsInHistoryAndSettings() throws {
        for name in ["Robin", "Jamie Ellis"] {
            try repository.git("-c", "user.name=" + name, "-c", "user.email=" + UUID().uuidString + "@example.invalid",
                               "commit", "--allow-empty", "-m", "Changes by " + name)
        }
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "reviewer"
        launch()
        expectText("Changes by Jamie Ellis")
        captureTheme("History author icons")
        let row = app.tables["Commit history"].descendants(matching: .tableRow)
            .containing(.staticText, identifier: "Changes by Jamie Ellis").firstMatch
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5)).rightClick()
        XCTAssertTrue(appMenuItems["Create Tag Here…"].waitForExistence(timeout: 3))
        XCTAssertFalse(appMenuItems["Assign avatar…"].exists)
        app.typeKey(.escape, modifierFlags: [])
        app.buttons["Settings"].click()
        app.buttons["Accounts"].click()
        expectText("reviewer")
        captureTheme("Settings account icon")
        app.buttons["Git & Commits"].click()
        expectText("Full Name")
        expectText("Email Address")
        expectText("e2e@example.invalid")
        XCTAssertFalse(app.buttons["Choose my avatar"].exists)
        captureTheme("Git author identity")
    }

    func testGraphScrollsWithoutShiftingNeighboringColumns() throws {
        let tree = try repository.git("rev-parse", "HEAD^{tree}")
        let base = try repository.git("rev-parse", "HEAD")
        let parents = try (1...12).map { index in
            try repository.git("commit-tree", tree, "-p", base, "-m", "Parallel change \(index)")
        }
        let merge = try repository.runGit(["commit-tree", tree, "-m", "Dense graph"] + parents.flatMap { ["-p", $0] })
        try repository.git("update-ref", "refs/heads/main", merge)
        app.launchArguments += ["-historyGraphWidth", "54"]
        launch()

        let scroller = app.scrollBars["Scroll graph horizontally"].firstMatch
        XCTAssertTrue(scroller.waitForExistence(timeout: 5))
        let messageHeader = app.splitters["Commit message column width"]
        XCTAssertTrue(messageHeader.exists)
        let commit = app.staticTexts["Parallel change 1"].firstMatch
        XCTAssertTrue(commit.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(scroller.frame.minY, commit.frame.maxY)
        let messageX = messageHeader.frame.midX
        scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).click()
        let value = try XCTUnwrap((scroller.value as? NSNumber)?.doubleValue)
        XCTAssertGreaterThan(value, 0)
        XCTAssertEqual(messageHeader.frame.midX, messageX, accuracy: 1)
    }

    func testCommitInspectorShowsTitleAboveMetadataMessageAndFiles() throws {
        let subject = "Document deployment steps"
        let message = "Include the staging checklist for the next release."
        try repository.git("switch", "-c", "feature/staging-checklist")
        try repository.write("checklist.md", "Staging checklist")
        try repository.git("add", "checklist.md")
        try repository.git("commit", "-m", subject, "-m", message)
        let sha = String(try repository.git("rev-parse", "HEAD").prefix(7))
        try repository.git("tag", "staging-preview")
        try repository.git("switch", "main")
        try repository.git("commit", "--allow-empty", "-m", "Update main")
        try repository.git("merge", "--no-ff", "-m", "Merge staging checklist", "feature/staging-checklist")

        app.launchArguments += ["-appTheme", "notes-warm-paper", "-historyInspectorWidth", "246"]
        launch()
        let graphTitle = app.tables["Commit history"].staticTexts[subject].firstMatch
        clickVisible(graphTitle)

        let hash = app.staticTexts["commit:  " + sha].firstMatch
        let body = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", message, message)).firstMatch
        let files = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Changed files")).firstMatch
        let changedFile = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "checklist.md")).firstMatch
        let primaryAction = app.buttons["Switch to feature/staging-checklist"].firstMatch
        let more = app.buttons["More Branch Actions"].firstMatch
        let refs = app.buttons["References at this commit, 2"].firstMatch
        let branchTitle = app.staticTexts
            .matching(NSPredicate(format: "value == %@", "feature/staging-checklist")).firstMatch
        for element in [hash, body, files, changedFile, primaryAction, more, refs, branchTitle] {
            XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
        }
        let titles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "value == %@ OR label == %@", subject, subject))
        let title = try XCTUnwrap(titles.allElementsBoundByIndex.first { $0.frame.minX >= files.frame.minX - 1 })
        XCTAssertLessThan(hash.frame.maxY, title.frame.minY)
        XCTAssertLessThan(title.frame.maxY, body.frame.minY)
        XCTAssertLessThan(body.frame.maxY, files.frame.minY)
        XCTAssertLessThan(files.frame.maxY, changedFile.frame.minY)
        XCTAssertLessThan(refs.frame.maxY, branchTitle.frame.minY)
        XCTAssertLessThanOrEqual(branchTitle.frame.maxX, primaryAction.frame.minX)
        XCTAssertEqual(branchTitle.frame.midY, primaryAction.frame.midY, accuracy: 3)
        XCTAssertEqual(primaryAction.frame.midY, more.frame.midY, accuracy: 2)

        let disclosedBranch = app.buttons["Local · feature/staging-checklist"]
        let disclosedTag = app.buttons["Tag · staging-preview"]
        clickVisible(refs)
        XCTAssertTrue(disclosedBranch.waitForExistence(timeout: 5))
        XCTAssertTrue(disclosedTag.exists)
        clickVisible(refs)
        XCTAssertTrue(disclosedTag.waitForNonExistence(timeout: 5))

        XCTAssertFalse(app.buttons["Publish Branch"].exists)
        XCTAssertFalse(app.buttons["Merge into…"].exists)
        clickVisible(more)
        XCTAssertTrue(appMenuItems["Publish Branch"].waitForExistence(timeout: 5))
        XCTAssertTrue(appMenuItems["Merge into…"].exists)
        app.typeKey(.escape, modifierFlags: [])

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Branch actions beside a long reference name"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        hash.rightClick()
        XCTAssertTrue(appMenuItems["Copy Commit SHA"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(appMenuItems["Copy Commit Summary"].firstMatch.exists)
        app.typeKey(.escape, modifierFlags: [])
        clickVisible(changedFile)
        expectText("Staging checklist")
    }

    func testQuickLookReviewsFilesAndHunksAt125Percent() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        app.launchEnvironment["TRUGIT_TEST_PASTEBOARD"] = board.name.rawValue
        app.launchArguments += ["-commitInspectorTree", "NO", "-commitInspectorDescending", "NO"]
        let original = (1...80).map { "let value\($0) = \($0)\n" }
        try repository.write("Numbers.swift", original.joined())
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Original numbers")
        var edited = original
        for number in 1...34 { edited[number - 1] = "let value\(number) = \(number * 2)\n" }
        edited[79] = "let lastValue = 160\n"
        try repository.write("Numbers.swift", edited.joined())
        try repository.write("Summary.md", "Updated totals\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Double the numbers")
        launch(at: 125)
        let window = app.windows.firstMatch
        let width = window.frame.width
        clickVisible(app.buttons["Quick Look Numbers.swift"])
        let close = app.buttons["Close Quick Look"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let previous = app.buttons["Previous file"]
        XCTAssertFalse(previous.isEnabled)
        let span = close.frame.maxX - previous.frame.minX
        XCTAssertGreaterThan(span, width * 0.8)
        expectText("Hunk 1 of 2")
        captureTheme("Quick Look at 125 percent")
        clickVisible(app.buttons["Next hunk"])
        expectText("Hunk 2 of 2")
        let last = app.staticTexts["let lastValue = 160"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        XCTAssertTrue(last.isHittable)
        clickVisible(app.buttons["Expand Quick Look"])
        XCTAssertTrue(app.buttons["Restore Quick Look size"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(close.frame.maxX - previous.frame.minX, span)
        expectText("Hunk 2 of 2")
        clickVisible(app.buttons["Next file"])
        expectText("Updated totals")
        XCTAssertFalse(app.buttons["Next file"].isEnabled)
        XCTAssertFalse(app.buttons["Next hunk"].exists)
        clickVisible(app.buttons["Copy file path"])
        XCTAssertEqual(board.string(forType: .string), "Summary.md")
        app.typeKey(.leftArrow, modifierFlags: .option)
        expectText("Hunk 1 of 2")
        app.typeKey(.rightArrow, modifierFlags: .option)
        expectText("Updated totals")
        clickVisible(app.buttons["Open in main view"])
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        expectText("Updated totals")
        XCTAssertTrue(app.buttons["Back to changed files"].exists)
        clickVisible(app.buttons["Quick Look Numbers.swift"])
        expectText("Hunk 1 of 2")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        expectText("Updated totals")
        expectGit("", ["status", "--porcelain"])
    }

    func testQuickLookKeepsSplitViewAcrossReversedFilesAt150Percent() throws {
        let folder = "Sources/Application/History/CommitInspector/Presentation/Toolbar"
        let path = folder + "/LongNameForToolbarLayout.swift"
        try FileManager.default.createDirectory(at: repository.root.appendingPathComponent(folder),
                                                withIntermediateDirectories: true)
        try repository.write("Guide.md", "Reference at commit\n")
        try repository.write(path, "let original = 1\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "First snapshot")
        try repository.write(path, "let edited = 2\n")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Second snapshot")
        let head = try repository.git("rev-parse", "HEAD")
        app.launchArguments += ["-commitInspectorTree", "NO", "-commitInspectorDescending", "YES"]
        launch(at: 150)
        clickVisible(app.checkBoxes["View all files"])
        XCTAssertTrue(app.buttons["Quick Look Guide.md"].waitForExistence(timeout: 5))
        clickVisible(app.buttons["Quick Look " + path])
        expectText("File 1 of 2")
        clickVisible(app.descendants(matching: .any).matching(identifier: "Split").firstMatch)
        expectText("Commit " + head.prefix(7))
        expectText("let original = 1")
        expectText("let edited = 2")
        XCTAssertTrue(app.buttons["Close Quick Look"].isHittable)
        captureTheme("Quick Look split with a long path at 150 percent")
        clickVisible(app.buttons["Next file"])
        expectText("File 2 of 2")
        expectText("Reference at commit")
        expectText("Commit " + head.prefix(7))
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(app.buttons["Close Quick Look"].waitForNonExistence(timeout: 5))
        expectText("Reference at commit")
    }

    func testViewAllFilesLoadsUnchangedContentFromSelectedCommit() throws {
        try repository.write("guide.txt", "Published instructions")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Instructions")
        try repository.write("change.txt", "latest")
        try repository.git("add", ".")
        try repository.git("commit", "-m", "Second snapshot")
        launch()
        clickVisible(app.buttons["main, checked-out local branch"].firstMatch)
        clickVisible(app.checkBoxes["View all files"])
        clickVisible(app.buttons["guide.txt"])
        expectText("Published instructions")
        clickVisible(app.buttons["Back to changed files"])
        XCTAssertTrue(app.checkBoxes["View all files"].exists)
    }

    func testBinaryFileShowsBinaryStateAndBackReturnsToWorktree() throws {
        let data = Data([0, 2, 10, 80, 255])
        let file = repository.root.appendingPathComponent("sample.bin")
        try data.write(to: file)
        launch()
        clickVisible(app.buttons["sample.bin, Untracked"])
        expectText("Binary File Changed")
        clickVisible(app.buttons["Back to changed files"])
        XCTAssertTrue(app.buttons["Stage sample.bin"].exists)
        XCTAssertEqual(try Data(contentsOf: file), data)
        XCTAssertEqual(try repository.git("status", "--porcelain"), "?? sample.bin")
    }
}

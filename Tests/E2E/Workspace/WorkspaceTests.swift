import XCTest

final class WorkspaceTests: TruGitUITestCase {
    func testHangIsSavedDuringStallAndCanBeCopiedAfterRecovery() throws {
        let root = repository.root.appendingPathComponent(".git/diagnostics")
        app.launchEnvironment["TRUGIT_CRASH_TEST_ROOT"] = root.path
        app.launchEnvironment["TRUGIT_TEST_HANG"] = "1"
        launch()
        XCTAssertTrue(app.staticTexts["TruGit stopped responding"].waitForExistence(timeout: 18))
        let directory = root.appendingPathComponent("CrashReports")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let hangs = files.filter { $0.lastPathComponent.hasPrefix("Hang-") }
        XCTAssertEqual(hangs.count, 1)
        let report = try String(contentsOf: XCTUnwrap(hangs.first), encoding: .utf8)
        XCTAssertTrue(report.contains("Main thread recovered after"))
        XCTAssertTrue(report.contains("mostly waiting"))
        XCTAssertTrue(report.contains("TruGit.debug.dylib + 0x") || report.contains("TruGit + 0x"))
        XCTAssertFalse(report.contains(repository.root.path))
        clickVisible(app.buttons["View Report"])
        XCTAssertTrue(app.buttons["Reveal in Finder"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.sheets.firstMatch.screenshot())
        screenshot.name = "Recovered hang report"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        clickVisible(app.buttons["Copy Report"])
        XCTAssertTrue(app.buttons["Copied"].waitForExistence(timeout: 2))
        clickVisible(app.buttons["Done"])
    }

    func testCrashNoticeAndDeletionPersistAcrossLaunches() throws {
        let root = repository.root.appendingPathComponent(".git/diagnostics")
        let source = root.appendingPathComponent("DiagnosticReports")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let header = ["bundleID": "com.drewatkison.TruGit.E2E", "bug_type": "309", "incident_id": id,
                      "timestamp": Date.now.ISO8601Format(), "app_version": "3.0.1", "build_version": "82"]
        let details: [String: Any] = ["exception": ["type": "EXC_BAD_ACCESS", "signal": "SIGSEGV"],
                                      "procPath": "/Users/private/project", "asi": ["secret": ["confidential"]]]
        let ips = try JSONSerialization.data(withJSONObject: header) + Data([10]) + JSONSerialization.data(withJSONObject: details)
        let original = source.appendingPathComponent("TruGit-\(id).ips")
        try ips.write(to: original)
        app.launchEnvironment["TRUGIT_CRASH_TEST_ROOT"] = root.path
        launch()
        expectText("TruGit quit unexpectedly")
        let saved = root.appendingPathComponent("CrashReports/TruGit-\(id).txt")
        let report = try String(contentsOf: saved, encoding: .utf8)
        XCTAssertTrue(report.contains("EXC_BAD_ACCESS"))
        XCTAssertFalse(report.contains("confidential") || report.contains("/Users/"))
        clickVisible(app.buttons["Dismiss"])
        app.menuBars.menuBarItems["Help"].click()
        app.menuItems["Crash & Hang Reports…"].click()
        clickVisible(app.buttons["Delete"])
        clickVisible(app.buttons["Delete Report"])
        expectText("No Crash or Hang Reports")
        clickVisible(app.buttons["Done"])
        app.terminate()
        launch()
        app.menuBars.menuBarItems["Help"].click()
        app.menuItems["Crash & Hang Reports…"].click()
        expectText("No Crash or Hang Reports")
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
    }

    func testZoomButtonsLimitsAndReset() {
        app.launch() // Exercise the actual zoom preference without a command-line override.
        let reset = app.buttons["Reset app zoom"]
        clickVisible(reset)
        for level in [125, 150, 175] {
            clickVisible(app.buttons["Zoom In"])
            XCTAssertEqual(reset.value as? String, "\(level) percent")
        }
        XCTAssertFalse(app.buttons["Zoom In"].isEnabled)
        for level in [150, 125, 100, 75] {
            clickVisible(app.buttons["Zoom Out"])
            XCTAssertEqual(reset.value as? String, "\(level) percent")
        }
        XCTAssertFalse(app.buttons["Zoom Out"].isEnabled)
        app.typeKey("0", modifierFlags: .command)
        XCTAssertEqual(reset.value as? String, "100 percent")
    }

    func testSearchDistinguishesMatchingAndMissingCommit() throws { try verifySearch(at: 75) }
    func testMatchingCommitSearchAtDefaultZoom() throws { try verifySearch(at: 100) }

    func testCommandPaletteFindsStatusAndJumpsToHEAD() throws {
        try repository.git("commit", "--allow-empty", "-m", "Latest project commit")
        let head = try repository.git("rev-parse", "HEAD")
        launch()

        app.typeKey("k", modifierFlags: .command)
        let search = app.textFields["workspace-command-search"]
        enter("status", in: search)
        search.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Changes"].isSelected)

        app.typeKey("k", modifierFlags: .command)
        enter("latest HEAD", in: search)
        search.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        expectText("commit:  " + String(head.prefix(7)))
    }

    func testCommandPaletteSwitchesDirectlyToAnOpenRepository() throws {
        let other = try RepositoryFixture()
        defer { try? FileManager.default.removeItem(at: other.root) }
        let root = repository.root.path
        let destination = other.root.path
        let session = "{ paths = (\"\(root)\", \"\(destination)\"); selectedPath = \"\(root)\"; "
            + "aliases = { \"\(destination)\" = \"Tools Sandbox\"; }; }"
        let argument = try XCTUnwrap(app.launchArguments.firstIndex(of: "-repositorySession.v1"))
        app.launchArguments[argument + 1] = session
        launch()

        clickVisible(app.buttons["Command Palette"])
        let search = app.textFields["workspace-command-search"]
        enter("repo Tools Sandbox", in: search)
        search.typeKey(.return, modifierFlags: [])
        let breadcrumb = app.buttons["workspace-breadcrumb"]
        let selected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Tools Sandbox"), object: breadcrumb)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    private func verifySearch(at zoom: Int) throws {
        try repository.git("commit", "--allow-empty", "-m", "Locate the blue heron")
        let targetID = try repository.git("rev-parse", "HEAD")
        try repository.git("commit", "--allow-empty", "-m", "Later work")
        XCTAssertEqual(try repository.git("log", "--all", "--grep=blue heron", "--format=%s"), "Locate the blue heron")
        launch(at: zoom)
        clickVisible(app.buttons["Command Palette"])
        let commandSearch = app.textFields["workspace-command-search"]
        enter("Search Commit Messages", in: commandSearch)
        clickVisible(app.buttons["Search Commit Messages"])
        let field = app.textFields["Search commit messages on all branches"]
        enter("doesnotexist", in: field)
        expectText("No matching commits")
        enter("blue heron", in: field)
        let results = app.popovers.scrollViews.firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(results.frame.height, 0, "The search results need visible height to select a matching commit")
        let result = app.popovers.buttons["Locate the blue heron"].firstMatch
        clickVisible(result)
        XCTAssertFalse(field.exists)
        expectText("commit:  " + String(targetID.prefix(7)))
    }

    func testSettingsSectionsAndDevelopmentUpdateStatus() {
        launch(at: 150)
        clickVisible(app.buttons["Settings"])
        clickVisible(app.buttons["General"])
        expectText("Uncommitted Changes")
        expectText("This is a development build. Automatic updates are available in signed distribution builds.")
        clickVisible(app.buttons["Accounts"])
        expectText("Connected")
        XCTAssertFalse(app.secureTextFields["Personal access token"].exists)
        clickVisible(app.buttons["Replace token…"])
        expectText("Personal access token")
        clickVisible(app.buttons["Cancel"])
        XCTAssertTrue(app.secureTextFields["Personal access token"].waitForNonExistence(timeout: 5))
    }

    func testSettingsPanelPresentationAndDismissal() {
        launch()
        let title = app.staticTexts["TruGit Settings"]
        let window = app.windows.firstMatch
        let count = app.windows.count
        app.typeKey(",", modifierFlags: .command)
        expectText("TruGit Settings")
        XCTAssertEqual(app.windows.count, count)
        clickVisible(app.buttons["Shortcuts"])
        app.typeKey("k", modifierFlags: .command)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertFalse(app.textFields["workspace-command-search"].exists)
        expectText("Open TruGit Settings")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tables["Commit history"].waitForExistence(timeout: 5))

        app.typeKey("k", modifierFlags: .command)
        let search = app.textFields["workspace-command-search"]
        enter("Open TruGit Settings", in: search)
        search.typeKey(.return, modifierFlags: [])
        expectText("Open TruGit Settings")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).click()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertFalse(search.exists)

        clickVisible(app.buttons["Settings"])
        clickVisible(app.buttons["Close Settings"])
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        app.typeKey(",", modifierFlags: .command)
        expectText("TruGit Settings")
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        app.menuBars.menuBarItems["TruGit"].click()
        app.menuItems["Settings…"].click()
        clickVisible(app.buttons["Done"])
        expectText("Saved TruGit settings")
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    func testSettingsGearInScrolledWorkspaceAtMaximumZoom() {
        launch(at: 175)
        let gear = app.buttons["Settings"]
        let window = app.windows.firstMatch
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        if !window.frame.contains(gear.frame) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05))
                .scroll(byDeltaX: -1000, deltaY: 0)
        }
        XCTAssertTrue(gear.isHittable)
        gear.click()
        expectText("TruGit Settings")
        XCTAssertTrue(window.frame.contains(app.buttons["Done"].frame))
        app.buttons["Done"].click()
    }

    func testSettingsTabsAtEveryZoom() {
        let sections = [("General", "Uncommitted Changes"), ("Git & Commits", "Commit Button Action"),
                        ("Accounts", "Connected"), ("Themes & Avatars", themeNames[0]),
                        ("Shortcuts", "Quick Open / Command Palette")]
        for zoom in [75, 100, 125, 150, 175] {
            launch(at: zoom)
            // The toolbar may be outside the horizontal viewport at maximum zoom.
            app.typeKey(",", modifierFlags: .command)
            expectText("TruGit Settings")
            for (name, label) in sections {
                let button = app.buttons[name]
                button.click()
                let content = name == "Themes & Avatars" ? app.buttons[label] : app.staticTexts[label].firstMatch
                XCTAssertTrue(content.exists || content.waitForExistence(timeout: 3))
                XCTAssertTrue(button.isSelected)
                XCTAssertTrue(app.buttons["Done"].isHittable)
                captureTheme("Settings \(zoom) \(name)")
            }
            clickVisible(app.buttons["Done"])
            app.terminate()
        }
    }

    func testSettingsMigratesLastSection() {
        let arguments = app.launchArguments
        for (old, new) in [("Updates", "General"), ("Workspace", "General"), ("GitHub", "Accounts"),
                           ("Avatars", "Themes & Avatars"), ("Appearance", "Themes & Avatars"), ("Shortcuts", "Shortcuts")] {
            app.launchArguments = arguments + ["-settingsSection", old]
            launch()
            clickVisible(app.buttons["Settings"])
            expectText("TruGit Settings")
            XCTAssertTrue(app.buttons[new].isSelected)
            app.terminate()
        }
    }

    func testColorThemePersistsAndCanBeReverted() {
        launch()
        openAppearance()
        for name in themeNames { XCTAssertTrue(app.buttons[name].isHittable, name) }
        app.buttons["Sonoma Daylight"].click()
        XCTAssertTrue(app.buttons["Sonoma Daylight"].isSelected)
        app.terminate()

        launch()
        openAppearance()
        XCTAssertTrue(app.buttons["Sonoma Daylight"].isSelected)
        app.buttons["Sequoia Obsidian"].click()
        XCTAssertTrue(app.buttons["Sequoia Obsidian"].isSelected)
    }

    func testRetiredAndInvalidThemesFallBackToSequoia() {
        let arguments = app.launchArguments
        for id in ["trugit", "cyberpunk2077", "unknown-theme"] {
            app.launchArguments = arguments + ["-appTheme", id]
            launch()
            openAppearance()
            XCTAssertTrue(app.buttons["Sequoia Obsidian"].isSelected)
            app.terminate()
        }
    }

    func testEveryThemeKeepsSelectedCommit() throws {
        // Exercise a secondary reference on the selected row as well as the checked-out badge.
        try repository.git("branch", "release")
        try repository.git("commit", "--allow-empty", "-m", "Second commit")
        launch()
        clickVisible(app.tables["Commit history"].staticTexts["Baseline"].firstMatch)
        let sha = String(try repository.git("rev-parse", "HEAD^").prefix(7))
        let hash = app.staticTexts["commit:  " + sha].firstMatch
        XCTAssertTrue(hash.waitForExistence(timeout: 5))
        for name in themeNames.dropFirst() + ["Sequoia Obsidian"] {
            switchTheme(to: name, captureSettings: true)
            XCTAssertTrue(hash.exists)
            // The accessibility tree drops the panel before its 300 ms fade finishes.
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            captureTheme("History " + name)
        }
    }

    func testFeedbackCreatesIssuesInTruGitWithVersion() throws {
        try repository.git("remote", "add", "origin", "https://github.com/example/other.git")
        let fixture = repository.root.appendingPathComponent("feedback.json")
        let receipt = repository.root.appendingPathComponent("issue.json")
        let destination = "/repos/Jdrew001/TruGit/issues"
        let responses: [String: Any] = ["pull": [:], "files": [], "writes": [destination: ["number": 42]]]
        try JSONSerialization.data(withJSONObject: responses).write(to: fixture)
        app.launchEnvironment["TRUGIT_PULL_FIXTURE"] = fixture.path
        app.launchEnvironment["TRUGIT_REQUEST_LOG"] = receipt.path
        launch()

        let version = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@ AND value CONTAINS %@",
                                                           "TruGit ", " · Build ")).firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        let installedVersion = try XCTUnwrap(version.value as? String)

        for (action, heading, label) in [("Report a Bug", "Bug report", "bug"),
                                         ("Request a Feature", "Feature request", "enhancement")] {
            let menu = app.menuButtons["Feedback"]
            clickVisible(menu)
            menu.menuItems[action + "…"].click()

            let submit = app.buttons["Submit Issue"]
            XCTAssertTrue(submit.waitForExistence(timeout: 5))
            XCTAssertFalse(submit.isEnabled)
            enter(" Example feedback ", in: app.textFields["Title"])
            XCTAssertFalse(submit.isEnabled)
            enter("Example details", in: app.textViews["Details"].firstMatch)
            clickVisible(submit)
            expectText("Created TruGit issue #42.")
            XCTAssertTrue(app.links["View Issue"].exists)

            let request = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: receipt)) as? [String: Any])
            XCTAssertEqual(request["path"] as? String, destination)
            let fields = try XCTUnwrap(request["fields"] as? [String: Any])
            XCTAssertEqual(fields["title"] as? String, "Example feedback")
            XCTAssertEqual(fields["labels"] as? [String], [label])
            XCTAssertEqual(fields["body"] as? String, "## \(heading)\n\nExample details\n\n## App version\n\n" + installedVersion)
            clickVisible(app.buttons["Done"])
        }
    }

    func testCloseLastTabAndCancelEmptyClone() {
        launch()
        app.typeKey("w", modifierFlags: .command)
        expectText("Add a Git Repository")
        clickVisible(app.buttons["Settings"])
        expectText("TruGit Settings")
        clickVisible(app.buttons["Done"])
        expectText("Add a Git Repository")
        clickVisible(app.buttons["Clone Repository…"])
        XCTAssertFalse(app.buttons["Clone"].isEnabled)
        clickVisible(app.buttons["Cancel"])
        expectText("Add a Git Repository")
    }
}

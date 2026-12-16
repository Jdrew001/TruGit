import XCTest

final class HostedReviewTests: TruGitUITestCase {
    private var receipt: URL { repository.root.appendingPathComponent(".git/request.json") }
    private var fixture: URL { repository.root.appendingPathComponent(".git/pull.json") }
    private var requestStarted: URL { fixture.appendingPathExtension("request-started") }
    private var diagnostics: URL { repository.root.appendingPathComponent(".git/diagnostics") }
    private let morePages = ["Link": "<https://api.github.com/next>; rel=\"next\""]

    override func setUpWithError() throws {
        try super.setUpWithError()
        try repository.git("remote", "add", "origin", "https://github.com/example/review.git")
        let bundled = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PullRequest", withExtension: "json"))
        try FileManager.default.copyItem(at: bundled, to: fixture)
        app.launchEnvironment["TRUGIT_PULL_FIXTURE"] = fixture.path
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = repository.root.lastPathComponent
        app.launchEnvironment["TRUGIT_REQUEST_LOG"] = receipt.path
        app.launchEnvironment["TRUGIT_CRASH_TEST_ROOT"] = diagnostics.path
    }

    private func assertNoHangs(file: StaticString = #filePath, line: UInt = #line) throws {
        let folder = diagnostics.appendingPathComponent("CrashReports")
        let hangs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Hang-") }
        for report in hangs {
            add(XCTAttachment(string: try String(contentsOf: report, encoding: .utf8)))
        }
        XCTAssertTrue(hangs.isEmpty, "Main thread hang recorded while reviewing a pull request", file: file, line: line)
    }

    private func openPR() {
        launch()
        openPullRequestsWithList()
        expectText("0 of 3 reviewed")
    }

    private func startOnOtherTab(_ other: RepositoryFixture) throws {
        let root = repository.root.path
        let session = try XCTUnwrap(app.launchArguments.firstIndex(of: "-repositorySession.v1"))
        app.launchArguments[session + 1] = "{ paths = (\"\(other.root.path)\", \"\(root)\"); selectedPath = \"\(other.root.path)\"; }"
    }

    private func writeCombinedAlert(_ number: Int, total: Int) throws {
        try writePages { _ in
            let node: [String: Any] = ["number": number, "title": "Review navigation",
                                       "viewerLatestReviewRequest": ["id": "request-\(number)"]]
            let result: [String: Any] = ["issueCount": 1, "nodes": [node]]
            let data: [String: Any] = ["repository": ["pullRequests": ["totalCount": total]],
                                       "assignments": result, "reviews": result]
            return ["/graphql/monitor|example/review|1": ["markStarted": true, "body": ["data": data]]]
        }
    }

    private func expectUnread(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        let value = NSPredicate(format: "value == %@", "\(count) unread")
        let expectation = XCTNSPredicateExpectation(predicate: value, object: app.buttons["Notifications"])
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed, file: file, line: line)
    }

    func testNotificationBellShowsCombinedAlertAndOpensPull() throws {
        let other = try RepositoryFixture()
        defer { try? FileManager.default.removeItem(at: other.root) }
        try startOnOtherTab(other)
        app.launchArguments += ["-notifyPullAssignments", "YES", "-notifyPullReviews", "YES", "-showPullRequestBadge", "NO"]
        app.launchEnvironment["TRUGIT_PULL_PERMISSION"] = "denied"
        try writeCombinedAlert(42, total: 7)
        launch()
        expectUnread(1)
        XCTAssertFalse(app.buttons["Pull Requests"].isSelected)
        let bell = app.buttons["Notifications"]
        XCTAssertLessThanOrEqual(bell.frame.maxX, app.buttons["Settings"].frame.minX)
        clickVisible(bell)
        let row = app.buttons["notification-example/review-42"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "PR assigned and review requested · example/review #42 · Review navigation")
        XCTAssertEqual(row.value as? String, "Unread")
        captureTheme("Combined PR notification with macOS banners denied")
        clickVisible(row)
        expectText("0 of 3 reviewed")
        XCTAssertTrue(app.buttons["Pull Requests"].isSelected)
        expectUnread(0)
        clickVisible(bell)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Read")
        clickVisible(app.buttons["Notification settings"])
        expectText("To receive alerts, allow TruGit in System Settings → Notifications.")
    }

    func testNotificationBellPersistsReadStatePerAccount() throws {
        app.launchArguments += ["-notifyPullAssignments", "YES", "-notifyPullReviews", "YES"]
        try writeCombinedAlert(42, total: 7)
        launch()
        expectUnread(1)
        clickVisible(app.buttons["Notifications"])
        clickVisible(app.buttons["Mark all as read"])
        app.typeKey(.escape, modifierFlags: [])
        expectUnread(0)
        app.terminate()

        launch()
        clickVisible(app.buttons["Notifications"])
        let row = app.buttons["notification-example/review-42"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Read")
        app.terminate()

        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "other-" + repository.root.lastPathComponent
        launch()
        expectUnread(1)
    }

    func testNewPullAlertSwitchesTabsAndBadgeUsesRepositoryTotal() throws {
        let other = try RepositoryFixture()
        defer { try? FileManager.default.removeItem(at: other.root) }
        try startOnOtherTab(other)
        app.launchArguments += ["-notifyPullAssignments", "YES", "-notifyPullReviews", "YES", "-showPullRequestBadge", "YES"]
        let log = repository.root.appendingPathComponent(".git/alerts.jsonl")
        app.launchEnvironment["TRUGIT_PULL_ALERT_LOG"] = log.path
        app.launchEnvironment["TRUGIT_PULL_AUTO_OPEN"] = "1"
        app.launchEnvironment["TRUGIT_PULL_POLL_SECONDS"] = "1"
        try writeCombinedAlert(41, total: 7)
        launch()
        waitForInboxRequest()
        let pulls = app.buttons["Pull Requests"]
        XCTAssertTrue(pulls.waitForExistence(timeout: 5))
        XCTAssertFalse(pulls.isSelected)
        XCTAssertFalse(FileManager.default.fileExists(atPath: log.path))
        try writeCombinedAlert(42, total: 123)
        expectText("0 of 3 reviewed")
        XCTAssertTrue(pulls.isSelected)
        XCTAssertEqual(pulls.value as? String, "123 open pull requests")
        let alerts = try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(alerts.count, 1)
        XCTAssertTrue(alerts[0].contains("PR assigned and review requested"))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Notification destination and compact badge"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testDeniedNotificationsKeepTheOpenCount() throws {
        app.launchArguments += ["-notifyPullAssignments", "NO", "-notifyPullReviews", "YES", "-showPullRequestBadge", "YES"]
        app.launchEnvironment["TRUGIT_PULL_PERMISSION"] = "denied"
        try writeCombinedAlert(42, total: 12)
        launch()
        let button = app.buttons["Pull Requests"]
        let count = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "12 open pull requests"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [count], timeout: 8), .completed)
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Repository badge in sidebar"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        clickVisible(app.buttons["Settings"])
        clickVisible(app.buttons["Accounts"])
        expectText("To receive alerts, allow TruGit in System Settings → Notifications.")
    }

    func testRelaunchRestoresSavedGitHubConnectionWithoutTokenPrompt() throws {
        app.launchEnvironment["TRUGIT_FIXTURE_ACCOUNT_RESTORE"] = "validate"
        try writePages { _ in ["/user||1": ["body": ["login": "reviewer"]]] }
        openPR()
        app.terminate()

        try writePages { _ in ["/user||1": ["body": ["login": "reviewer"], "delayMilliseconds": 4_500]] }
        launch()
        openPullRequestsWithList()
        let checking = app.descendants(matching: .any).matching(identifier: "github-connection-checking").firstMatch
        XCTAssertTrue(checking.waitForExistence(timeout: 5))
        XCTAssertFalse(app.secureTextFields["Personal access token"].exists)
        expectText("0 of 3 reviewed")
        XCTAssertFalse(app.secureTextFields["Personal access token"].exists)
    }

    func testFailedSavedConnectionCanRetryWithoutRequestingTokenAgain() throws {
        app.launchEnvironment["TRUGIT_FIXTURE_ACCOUNT_RESTORE"] = "validate"
        try writePages { _ in ["/user||1": ["status": 503, "body": ["message": "Temporarily unavailable"]]] }
        launch()
        openPullRequestsWithList()
        expectText("Couldn’t restore GitHub connection")
        XCTAssertFalse(app.secureTextFields["Personal access token"].exists)

        try writePages { _ in ["/user||1": ["body": ["login": "reviewer"]]] }
        clickVisible(app.buttons["Retry connection"])
        expectText("0 of 3 reviewed")
    }

    func testMissingSavedTokenOffersConnectionForm() {
        app.launchEnvironment["TRUGIT_FIXTURE_ACCOUNT_RESTORE"] = "missing"
        launch()
        openPullRequestsWithList()
        XCTAssertTrue(app.secureTextFields["Personal access token"].waitForExistence(timeout: 8))
    }

    private func checkRequest<Value: Equatable>(_ suffix: String, method: String = "POST", fields: [String: Value]) throws {
        let written = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: self.receipt.path)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [written], timeout: 8), .completed)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: receipt)) as? [String: Any])
        XCTAssertEqual(json["method"] as? String, method)
        XCTAssertEqual(json["path"] as? String, "/repos/example/review/" + suffix)
        XCTAssertEqual(json["fields"] as? [String: Value], fields)
    }

    private func openActions() {
        clickVisible(app.buttons["pull-request-actions"])
    }

    private func chooseAction(_ title: String) {
        openActions()
        clickVisible(app.buttons[title])
    }

    private func checkReadOnlyActions() {
        openActions()
        let openOnGitHub = app.buttons["Open on GitHub"]
        XCTAssertTrue(openOnGitHub.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Approve…"].exists)
        XCTAssertFalse(app.buttons["Merge pull request…"].exists)
        XCTAssertFalse(app.buttons["Close pull request…"].exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(openOnGitHub.waitForNonExistence(timeout: 3))
    }

    func testMergeConfirmsMethodAndHeadThenRefreshesInbox() throws {
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "author"
        openPR()
        chooseAction("Merge pull request…")
        clickVisible(app.buttons["Cancel"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
        chooseAction("Merge pull request…")
        expectText("example:feature")
        expectText("example/review:main")
        expectText("abc123")
        clickVisible(app.radioButtons["Squash and merge"])
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Confirm merge method and target"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        clickVisible(app.buttons["Confirm merge"])
        try checkRequest("pulls/42/merge", method: "PUT", fields: ["sha": "abc123", "merge_method": "squash"])
        expectSuccess("Merged #42 into example/review:main")
        expectText("No open pull requests")
        clickVisible(app.radioButtons["Closed"])
        let row = app.buttons["pull-request-42"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.hasSuffix("Merged"))
        checkReadOnlyActions()
    }

    func testChangedHeadPreventsMerge() throws {
        openPR()
        chooseAction("Merge pull request…")
        let content = try String(contentsOf: fixture, encoding: .utf8)
        try content.replacingOccurrences(of: "abc123", with: "abc456").write(to: fixture, atomically: true, encoding: .utf8)
        clickVisible(app.buttons["Confirm merge"])
        expectText("The pull request changed. Refresh and review the latest changes before merging.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
        XCTAssertFalse(app.buttons["Confirm merge"].exists)
        clickVisible(app.buttons["Refresh pull request"])
    }

    func testMergeHonorsRepositoryMethodsAndRechecksRules() throws {
        func permissions(_ state: String) throws {
            try writePages { _ in
                ["/graphql/actions||42": ["body": ["data": ["repository": [
                    "viewerPermission": "WRITE", "mergeCommitAllowed": false,
                    "squashMergeAllowed": false, "rebaseMergeAllowed": true,
                    "pullRequest": ["viewerCanClose": true, "viewerDidAuthor": false, "mergeStateStatus": state]
                ]]]]]
            }
        }
        try permissions("CLEAN")
        openPR()
        chooseAction("Merge pull request…")
        XCTAssertTrue(app.radioButtons["Rebase and merge"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.radioButtons["Squash and merge"].exists)
        XCTAssertFalse(app.radioButtons["Create a merge commit"].exists)
        try permissions("BLOCKED")
        clickVisible(app.buttons["Confirm merge"])
        expectText("GitHub is blocking this merge. Check required reviews, checks and branch rules.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
    }

    func testReadOnlyAccessDoesNotOfferMerge() throws {
        try writePages { _ in
            ["/graphql/actions||42": ["body": ["data": ["repository": [
                "viewerPermission": "READ", "mergeCommitAllowed": true,
                "pullRequest": ["viewerCanClose": false, "viewerDidAuthor": false, "mergeStateStatus": "CLEAN"]
            ]]]]]
        }
        openPR()
        openActions()
        XCTAssertTrue(app.buttons["Approve…"].exists)
        XCTAssertFalse(app.buttons["Merge pull request…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testDeniedMergeShowsTokenGuidanceAndKeepsPullOpen() throws {
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        let path = "/repos/example/review/pulls/42/merge"
        data["writeStatus"] = [path: 403]
        data["writes"] = [path: ["message": "Resource not accessible by personal access token"]]
        try JSONSerialization.data(withJSONObject: data).write(to: fixture, options: .atomic)
        openPR()
        chooseAction("Merge pull request…")
        clickVisible(app.buttons["Confirm merge"])
        try checkRequest("pulls/42/merge", method: "PUT", fields: ["sha": "abc123", "merge_method": "merge"])
        let hint = NSPredicate(format: "value CONTAINS %@", "Contents read and write access")
        XCTAssertTrue(app.staticTexts.matching(hint).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Confirm merge"].exists)
        clickVisible(app.buttons["Cancel"])
        XCTAssertTrue(app.buttons["pull-request-42"].exists)
    }

    func testClosingRequiresConfirmationAndMovesPullRequestToClosed() throws {
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        var closed = try XCTUnwrap(data["pull"] as? [String: Any])
        closed["state"] = "closed"
        var writes = try XCTUnwrap(data["writes"] as? [String: Any])
        writes["/repos/example/review/pulls/42"] = closed
        data["writes"] = writes
        try JSONSerialization.data(withJSONObject: data).write(to: fixture, options: .atomic)

        openPR()
        let actions = app.buttons["pull-request-actions"]
        clickVisible(actions)
        app.buttons["Close pull request…"].click()
        clickVisible(app.buttons["Cancel"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))

        app.buttons["pull-request-42"].rightClick()
        clickVisible(appMenuItems["Close pull request…"])
        clickVisible(app.buttons["Close Pull Request"])
        try checkRequest("pulls/42", method: "PATCH", fields: ["state": "closed"])
        expectText("No open pull requests")
        expectText("Pull request #42 is no longer in these results")
        XCTAssertFalse(actions.exists)

        clickVisible(app.radioButtons["Closed"])
        let item = app.buttons["pull-request-42"]
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        XCTAssertTrue(item.label.hasSuffix("Closed"))
    }

    func testCommentAndReplyGoToTheirOwnThreads() throws {
        openPR()
        clickVisible(app.buttons["Conversation"])
        expectText("Fixture PR description.")
        let feed = app.scrollViews["pull-request-conversation"]
        feed.scroll(byDeltaX: 0, deltaY: -200)
        enter("General feedback", in: app.textFields["Write a comment…"])
        clickVisible(app.buttons["Comment"])
        try checkRequest("issues/42/comments", fields: ["body": "General feedback"])
        try FileManager.default.removeItem(at: receipt)
        clickVisible(app.buttons["reply-inline-3"])
        enter("Thread reply", in: app.textFields["Write a reply…"])
        clickVisible(app.buttons["Send reply"])
        try checkRequest("pulls/42/comments/3/replies", fields: ["body": "Thread reply"])
    }

    func testConversationQuotePreviewAndFileNavigation() throws {
        openPR()
        clickVisible(app.buttons["Conversation"])
        expectText("First comment")
        clickVisible(app.buttons["quote-comment-1"])
        clickVisible(app.buttons["Preview"])
        expectText("> First comment…")
        clickVisible(app.buttons["Code"])
        clickVisible(app.buttons["Preview"])
        expectText("> First comment…\n\n `code`")
        clickVisible(app.buttons["Write"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
        let feed = app.scrollViews["pull-request-conversation"]
        feed.scroll(byDeltaX: 0, deltaY: 700)
        clickVisible(feed.buttons["Sources/Alpha.swift:1"])
        expectText("Sources/Alpha.swift")
        clickVisible(app.buttons["Conversation"])
        feed.scroll(byDeltaX: 0, deltaY: -200)
        clickVisible(app.buttons["Comment"])
        try checkRequest("issues/42/comments", fields: ["body": "> First comment…\n\n `code`"])
    }

    func testConversationDescriptionAndChecks() throws {
        try writePages { data in
            var pull = try XCTUnwrap(data["pull"] as? [String: Any])
            pull["body"] = "Summary\n\n## Context\n\n" + String(repeating: "More details about the change. ", count: 52) +
                "\n\n## Verification Checklist\n\n- [ ] Verify the checkout"
            pull["mergeable"] = true
            let check: [String: Any] = ["id": 9, "name": "Test checkout", "conclusion": "failure",
                                         "output": ["summary": "One failing assertion"]]
            return [
                "/repos/example/review/pulls/42||1": ["body": pull],
                "/repos/example/review/commits/abc123/check-runs||1": ["body": ["check_runs": [check]]],
                "/repos/example/review/commits/abc123/status||1": ["body": ["statuses": [] as [String]]]
            ]
        }
        openPR()
        clickVisible(app.buttons["Conversation"])
        clickVisible(app.buttons["Show full description & checklist"])
        XCTAssertTrue(app.buttons["Verify the checkout"].waitForExistence(timeout: 5))
        clickVisible(app.buttons["Collapse description"])
        let feed = app.scrollViews["pull-request-conversation"]
        feed.scroll(byDeltaX: 0, deltaY: -1100)
        let check = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Test checkout'")).firstMatch
        clickVisible(check)
        expectText("One failing assertion")
        XCTAssertFalse(app.staticTexts["No conflicts with base branch · All checks green"].exists)
    }

    func testConversationPollsOnlyActiveChecksAndPreservesDraft() throws {
        func writeChecks(complete: Bool, trackChecks: Bool = false) throws {
            try writePages { _ in
                let run: [String: Any] = ["id": 9, "name": "Build", "status": "completed", "conclusion": "failure"]
                let status: [String: Any] = ["id": complete ? 12 : 11, "context": "Integration",
                                             "state": complete ? "success" : "pending"]
                return [
                    "/repos/example/review/commits/abc123/check-runs||1": [
                        "body": ["check_runs": [run]], "markStarted": trackChecks
                    ],
                    "/repos/example/review/commits/abc123/status||1": ["body": ["statuses": [status]]],
                    "/repos/example/review/issues/42/comments||1": ["body": [], "markStarted": complete]
                ]
            }
        }
        func expectNoRequests() {
            let request = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                FileManager.default.fileExists(atPath: self.requestStarted.path)
            }, object: nil)
            request.isInverted = true
            XCTAssertEqual(XCTWaiter.wait(for: [request], timeout: 17), .completed)
        }

        try writeChecks(complete: false)
        openPR()
        clickVisible(app.buttons["Conversation"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Integration'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        XCTAssertEqual(row.value as? String, "pending")
        clickVisible(app.buttons["Files changed"])
        try writeChecks(complete: false, trackChecks: true)
        expectNoRequests()

        try writeChecks(complete: false)
        clickVisible(app.buttons["Conversation"])
        clickVisible(row)
        let field = app.textFields["Write a comment…"]
        enter("Draft feedback", in: field)
        try writeChecks(complete: true)
        let success = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'success'"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [success], timeout: 20), .completed)
        XCTAssertEqual(field.value as? String, "Draft feedback")
        XCTAssertTrue(app.staticTexts["Success"].exists)
        try writeChecks(complete: true, trackChecks: true)
        expectNoRequests()
    }

    func testConversationRequestReviewerUsesCurrentPull() throws {
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        var writes = try XCTUnwrap(data["writes"] as? [String: Any])
        let route = "/repos/example/review/pulls/42/requested_reviewers"
        writes[route] = data["pull"]
        data["writes"] = writes
        try JSONSerialization.data(withJSONObject: data).write(to: fixture, options: .atomic)
        openPR()
        clickVisible(app.buttons["Conversation"])
        expectText("First comment")
        let feed = app.scrollViews["pull-request-conversation"]
        feed.scroll(byDeltaX: 0, deltaY: -1200)
        clickVisible(app.buttons["Request"])
        enter("reviewer-example", in: app.textFields["GitHub username"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
        clickVisible(app.buttons["Request review"])
        try checkRequest("pulls/42/requested_reviewers", fields: ["reviewers": ["reviewer-example"]])
    }

    func testCreatePullRequestUsesSelectedBranchesAndDescription() throws {
        try repository.git("switch", "-c", "topic")
        openPR()
        clickVisible(app.buttons["New PR"])
        let submit = app.buttons["Create pull request"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertFalse(submit.isEnabled)
        enter("Fixture change", in: app.textFields["PR title"])
        enter("Verify these changes", in: app.descendants(matching: .any).matching(identifier: "Describe your changes…").firstMatch)
        clickVisible(submit)
        try checkRequest("pulls", fields: ["base": "main", "head": "topic", "title": "Fixture change", "body": "Verify these changes"])
    }

    func testAuthorCanOnlySubmitCommentOnOwnPullRequest() throws {
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "author"
        openPR()
        openActions()
        XCTAssertFalse(app.buttons["Approve…"].exists)
        XCTAssertTrue(app.buttons["Open on GitHub"].exists)
        app.buttons["Comment…"].click()
        expectText("You can comment on your own pull request.")
        XCTAssertFalse(app.buttons["Approve PR"].exists)
        XCTAssertFalse(app.buttons["Submit comment"].isEnabled)
        enter("Author follow-up", in: app.textFields["Write your review…"])
        clickVisible(app.buttons["Submit comment"])
        try checkRequest("pulls/42/reviews", fields: ["event": "COMMENT", "body": "Author follow-up", "commit_id": "abc123"])
    }

    func testApproveUsesReviewedCommit() throws {
        openPR()
        openActions()
        app.buttons["Approve…"].hover()
        for action in ["Comment…", "Approve…", "Request changes…", "Merge pull request…", "Open on GitHub", "Close pull request…"] {
            XCTAssertTrue(app.buttons[action].waitForExistence(timeout: 3), action)
        }
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "PR actions with approval highlighted"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        clickVisible(app.buttons["Approve…"])
        clickVisible(app.buttons["Approve PR"])
        try checkRequest("pulls/42/reviews", fields: ["event": "APPROVE", "body": "", "commit_id": "abc123"])
    }

    func testApprovalRevealsSavedSummaryWhileConversationCatchesUp() throws {
        let reviewRoute = "/repos/example/review/pulls/42/reviews"
        let body = "Verified the **checkout** flow."
        let reviewer = try XCTUnwrap(app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"])
        let review: [String: Any] = ["id": 700, "state": "APPROVED", "body": body,
                                     "user": ["login": reviewer], "submitted_at": "2026-11-23T21:30:00Z"]
        let comments: [[String: Any]] = (0..<35).map { index in
            ["id": 100 + index, "user": ["login": "author"], "body": "Earlier comment \(index)"]
        }
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        var writes = try XCTUnwrap(data["writes"] as? [String: Any])
        writes[reviewRoute] = review
        data["writes"] = writes
        try JSONSerialization.data(withJSONObject: data).write(to: fixture, options: .atomic)
        try writePages { _ in ["/repos/example/review/issues/42/comments||1": ["body": comments]] }

        openPR()
        chooseAction("Approve…")
        enter(body, in: app.textFields["Write your review…"])
        clickVisible(app.buttons["Approve PR"])
        try checkRequest("pulls/42/reviews", fields: ["event": "APPROVE", "body": body, "commit_id": "abc123"])

        expectText("approved")
        expectText("Verified the checkout flow.")
        expectText("Threads 26–37 of 37")
        let conversation = app.scrollViews["pull-request-conversation"]
        let summary = app.staticTexts["Verified the checkout flow."].firstMatch
        XCTAssertTrue(conversation.frame.intersects(summary.frame))

        var updated = review
        updated["body"] = "Saved summary from GitHub."
        try writePages { _ in
            ["/repos/example/review/issues/42/comments||1": ["body": comments],
             reviewRoute + "||1": ["body": [updated]]]
        }
        clickVisible(app.buttons["Refresh pull requests"])
        expectText("Saved summary from GitHub.")
        expectText("Threads 26–37 of 37")
        XCTAssertFalse(summary.exists)
    }

    func testConversationRendersMarkdownBlocks() throws {
        let markdown = """
        ## Validation

        This follows the **checkout** flow using `cartID`.

        - [x] Orders are saved

        > Retry failed requests.

        ```swift
        let ready = true
        print(ready)
        ```

        | Check | Result |
        | --- | --- |
        | Build | Pass |
        """
        let comment: [String: Any] = ["id": 1, "user": ["login": "author"], "body": markdown]
        try writePages { _ in ["/repos/example/review/issues/42/comments||1": ["body": [comment]]] }

        openPR()
        clickVisible(app.buttons["Conversation"])
        for text in ["Validation", "This follows the checkout flow using `cartID`.", "Orders are saved",
                     "Retry failed requests.", "swift"] {
            expectText(text)
        }
        let syntax = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@",
                                                          "let ready = true", "let ready = true")).firstMatch
        XCTAssertTrue(syntax.waitForExistence(timeout: 10))
        app.scrollViews["pull-request-conversation"].scroll(byDeltaX: 0, deltaY: -210)
        expectText("Check")
        expectText("Pass")
    }

    func testRequestChangesRequiresSummary() throws {
        openPR()
        chooseAction("Request changes…")
        XCTAssertTrue(app.popovers.buttons["Request changes"].firstMatch.waitForExistence(timeout: 5))
        let submit = try XCTUnwrap(app.popovers.buttons.matching(identifier: "Request changes").allElementsBoundByIndex.last)
        XCTAssertFalse(submit.isEnabled)
        enter("Handle missing data", in: app.textFields["What needs to change?"])
        clickVisible(submit)
        try checkRequest("pulls/42/reviews", fields: ["event": "REQUEST_CHANGES", "body": "Handle missing data", "commit_id": "abc123"])
    }

    func testChangedHeadPreventsSubmittingStaleReview() throws {
        openPR()
        chooseAction("Approve…")
        var content = try String(contentsOf: fixture, encoding: .utf8)
        content = content.replacingOccurrences(of: "abc123", with: "abc456")
        try content.write(to: fixture, atomically: true, encoding: .utf8)
        clickVisible(app.buttons["Approve PR"])
        expectText("The pull request changed. Refresh and review the latest changes before submitting.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
    }

    private func writePages(_ make: ([String: Any]) throws -> [String: Any]) throws {
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        data["pages"] = try make(data)
        try JSONSerialization.data(withJSONObject: data).write(to: fixture, options: .atomic)
    }

    private func waitForInboxRequest() {
        let started = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: self.requestStarted.path)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 6), .completed)
    }

    func testPullRequestMenuOmitsAvatarAssignment() {
        openPR()
        let pull = app.buttons["pull-request-42"]
        XCTAssertTrue(pull.waitForExistence(timeout: 5))
        captureTheme("Pull request author avatar")
        pull.rightClick()
        XCTAssertTrue(appMenuItems["Close pull request…"].waitForExistence(timeout: 3))
        XCTAssertFalse(appMenuItems["Assign avatar…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testMyReviewFiltersAcrossPagesAndShowsDevin() throws {
        try writePages { data in
            let first = try XCTUnwrap(data["pull"] as? [String: Any])
            var devin = first
            devin["number"] = 88
            devin["title"] = "Update billing summary"
            devin["user"] = ["login": "dev-ai-integration[bot]"]
            var draft = devin
            draft["number"] = 89
            draft["title"] = "Polish billing summary"
            draft["draft"] = true
            let empty: [String: Any] = ["nodes": []]
            let pulls: [String: Any] = [
                "pr42": ["submitted": empty, "decision": empty, "viewerLatestReviewRequest": ["id": "RR42"]],
                "pr88": [
                    "submitted": ["nodes": [["state": "COMMENTED"]]],
                    "decision": ["nodes": [["state": "APPROVED"]]],
                    "viewerLatestReviewRequest": NSNull()
                ],
                "pr89": [
                    "submitted": empty,
                    "decision": ["nodes": [["state": "CHANGES_REQUESTED"]]],
                    "viewerLatestReviewRequest": NSNull()
                ]
            ]
            return [
                "/repos/example/review/pulls|open|1": [
                    "body": [first], "headers": ["Link": "<https://api.github.com/next>; rel=\"next\""]
                ],
                "/repos/example/review/pulls|open|2": ["body": [devin, draft]],
                "/graphql||1": ["body": ["data": ["repository": pulls]]]
            ]
        }

        app.launchArguments += ["-appTheme", "high-contrast-aaa"]
        openPR()
        let requested = app.buttons["pull-request-42"]
        let approved = app.buttons["pull-request-88"]
        XCTAssertEqual(requested.value as? String, "Review requested from me")
        XCTAssertTrue(approved.waitForExistence(timeout: 5))

        chooseReviewFilter("Approved by me")
        XCTAssertTrue(approved.waitForExistence(timeout: 10))
        XCTAssertEqual(approved.value as? String, "My review: Approved")
        XCTAssertTrue(approved.label.contains("dev-ai-integration[bot]"))
        XCTAssertFalse(requested.exists)
        expectText("Pull request #42 is no longer in these results")
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "TruGit inbox with Devin and review status"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        chooseReviewFilter("Changes requested by me")
        let draft = app.buttons["pull-request-89"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        XCTAssertTrue(draft.label.hasSuffix("Draft"))
        XCTAssertEqual(draft.value as? String, "My review: Changes requested")
        clickVisible(app.buttons["Expand pull request list"])
        expectText("Review state")
        XCTAssertEqual(draft.value as? String, "My review: Changes requested")

        chooseReviewFilter("Requested from me")
        XCTAssertTrue(requested.waitForExistence(timeout: 10))
        XCTAssertFalse(approved.exists)
    }

    func testUnavailableReviewStatusIsNotTreatedAsUnreviewed() throws {
        try writePages { _ in
            ["/graphql||1": ["body": ["errors": [["message": "Access denied"]]]]]
        }
        openPR()
        let pull = app.buttons["pull-request-42"]
        XCTAssertEqual(pull.value as? String, "My review status unavailable")

        chooseReviewFilter("No review from me")
        expectText("Some review statuses are unavailable.")
        XCTAssertFalse(pull.exists)

        try writePages { _ in [:] }
        clickVisible(app.links["Retry review status"])
        XCTAssertTrue(pull.waitForExistence(timeout: 10))
        XCTAssertEqual(pull.value as? String, "No review from me")
    }

    private func chooseReviewFilter(_ title: String) {
        let menu = app.descendants(matching: .any).matching(identifier: "My review").firstMatch
        clickVisible(menu)
        clickVisible(appMenuItems[title])
    }

    func testExpandedInboxShowsMetadataAndFindsAPullOutsideTheList() throws {
        try writePages { data in
            var other = try XCTUnwrap(data["pull"] as? [String: Any])
            other["number"] = 88
            other["title"] = "Move billing to the new ledger"
            other["user"] = ["login": "octavia"]
            other["draft"] = true
            return ["/search/issues||1|repo:example/review is:pr is:open author:octavia": ["body": ["items": [other]]]]
        }
        openPR()
        clickVisible(app.buttons["Expand pull request list"])
        expectText("Author")
        expectText("Last activity")
        let original = app.buttons["pull-request-42"]
        XCTAssertTrue(original.exists)
        XCTAssertTrue(original.label.contains("Review navigation"))
        XCTAssertTrue(original.label.contains("author"))
        XCTAssertTrue(original.label.contains("2026"))

        enter("@octavia", in: app.textFields["Search pull requests"])
        let result = app.buttons["pull-request-88"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(result.label.contains("Move billing to the new ledger"))
        XCTAssertTrue(result.label.contains("octavia"))
        XCTAssertTrue(result.label.contains("Draft"))
        XCTAssertFalse(original.exists)
    }

    private func prepareLinkedPull() throws {
        try writePages { data in
            var linked = try XCTUnwrap(data["pull"] as? [String: Any])
            linked["number"] = 99
            linked["title"] = "Linked closed pull request"
            linked["html_url"] = "https://github.com/other/project/pull/99"
            linked["state"] = "closed"
            return [
                "/repos/other/project/pulls|open|1": ["body": []],
                "/repos/other/project/pulls/99||1": ["body": linked],
                "/repos/other/project/pulls/99/files||1": ["body": try XCTUnwrap(data["files"])]
            ]
        }
    }

    func testCommandPaletteOpensPRLinksFromHistoryAndAnotherPR() throws {
        try prepareLinkedPull()
        launch()
        let search = app.textFields["workspace-command-search"]
        app.typeKey("k", modifierFlags: .command)
        enter("go to pr", in: search)
        search.typeKey(.return, modifierFlags: [])
        expectText("https://github.com/owner/repo/pull/123")
        enter("https://github.com.example/example/review/pull/42", in: search)
        expectText("Enter a link to a pull request on github.com.")
        search.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(search.exists)
        enter("https://github.com/example/review/pull/42", in: search)
        search.typeKey(.return, modifierFlags: [])
        expectText("Review navigation")
        expectText("0 of 3 reviewed")

        app.typeKey("k", modifierFlags: .command)
        enter("https://github.com/other/project/pull/99/files#diff-42", in: search)
        XCTAssertEqual(app.buttons["Go to PR"].value as? String, "other/project #99")
        search.typeKey(.return, modifierFlags: [])
        expectText("Linked closed pull request")
        expectText("#99")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
    }

    func testOpenLinkLoadsClosedPullRequestFromAnotherRepository() throws {
        try prepareLinkedPull()
        openPR()
        clickVisible(app.buttons["Open PR Link…"])
        let field = app.textFields["pull-request-url"]
        let open = app.sheets.buttons["Open Pull Request"]
        enter("https://github.com.example/other/project/pull/99", in: field)
        XCTAssertFalse(open.isEnabled)
        enter("https://github.com/other/project/pull/99/files#diff-42", in: field)
        clickVisible(open)
        expectText("Linked closed pull request")
        expectText("#99")
        expectText("struct Alpha {")
        checkReadOnlyActions()
    }

    func testDiffShowsOldAndNewCodeAndKeepsFileAcrossTabs() throws {
        try writePages { _ in
            let comments: [[String: Any]] = (0..<16).map { index in
                ["id": 100 + index, "user": ["login": "author"], "body": "Review thread \(index)"]
            }
            return ["/repos/example/review/issues/42/comments||1": ["body": comments]]
        }
        openPR()
        expectText("Old")
        expectText("New")
        expectText("New lines 24–30")
        for line in ["let size = 20", "let size = 50", "tenant.inbox"] {
            let code = app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", line, line)).firstMatch
            XCTAssertTrue(code.waitForExistence(timeout: 10))
        }
        let context = app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@",
                                                            "return try await cache.load", "return try await cache.load")).firstMatch
        XCTAssertTrue(context.exists)
        clickVisible(app.buttons["Changes only"])
        XCTAssertFalse(context.exists)
        clickVisible(app.buttons["Changes only"])
        XCTAssertTrue(context.exists)
        clickVisible(app.buttons["Wrap lines"])
        clickVisible(app.buttons["Wrap lines"])
        clickVisible(app.buttons["Sources/Bravo.swift"])
        clickVisible(app.buttons["Conversation"])
        expectText("Fixture PR description.")
        let conversation = app.scrollViews["pull-request-conversation"]
        conversation.scroll(byDeltaX: 0, deltaY: -2_000)
        let last = app.staticTexts["Review thread 15"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 8))
        XCTAssertTrue(conversation.frame.intersects(last.frame))
        let threadPosition = last.frame.minY - conversation.frame.minY
        // Neither loaded pane should refetch until an explicit refresh or write.
        try writePages { data in
            ["/repos/example/review/issues/42/comments||1": ["markStarted": true, "body": []],
             "/repos/example/review/pulls/42/files||1": ["markStarted": true, "body": try XCTUnwrap(data["files"])]]
        }
        clickVisible(app.buttons["Files changed"])
        expectText("Sources/Bravo.swift")
        expectText("struct Bravo {}")
        clickVisible(app.buttons["Conversation"])
        XCTAssertTrue(last.waitForExistence(timeout: 8))
        XCTAssertEqual(last.frame.minY - conversation.frame.minY, threadPosition, accuracy: 4)
        XCTAssertFalse(FileManager.default.fileExists(atPath: requestStarted.path))
        try assertNoHangs()
    }

    func testForkSummaryShowsFullRefsAndUsesGitHubWhenPermissionsAreUnknown() throws {
        let headRef = "feature/long-review-branch-name-with-a-distinct-endpoint"
        let baseRef = "release/long-destination-branch-name-with-a-distinct-endpoint"
        try writePages { data in
            var pull = try XCTUnwrap(data["pull"] as? [String: Any])
            pull["head"] = ["label": "contributor:\(headRef)", "ref": headRef, "sha": "abc123",
                            "repo": ["full_name": "contributor/forked-project"]]
            pull["base"] = ["label": "example:\(baseRef)", "ref": baseRef, "sha": "def456",
                            "repo": ["full_name": "example/review"]]
            return ["/repos/example/review/pulls/42||1": ["body": pull],
                    "/graphql/actions||42": ["status": 403, "body": ["message": "Permission lookup denied"]]]
        }

        launch(at: 150)
        openPullRequestsWithList()
        expectText("Review navigation")
        expectText("Updated Nov 22, 2026")
        expectText("From")
        expectText("Into")
        let from = app.staticTexts["pull-request-from"].firstMatch
        let into = app.staticTexts["pull-request-into"].firstMatch
        XCTAssertTrue(from.exists)
        XCTAssertTrue(into.exists)
        XCTAssertEqual(from.value as? String, "contributor/forked-project:\(headRef)")
        XCTAssertEqual(into.value as? String, "example/review:\(baseRef)")
        XCTAssertLessThan(from.frame.midY, into.frame.midY)
        checkReadOnlyActions()
    }

    func testDraftPullAllowsReviewCommentsWithoutADecision() throws {
        try writePages { data in
            var pull = try XCTUnwrap(data["pull"] as? [String: Any])
            pull["draft"] = true
            return ["/repos/example/review/pulls/42||1": ["body": pull]]
        }
        openPR()
        expectText("Draft")
        openActions()
        XCTAssertFalse(app.buttons["Merge pull request…"].exists)
        XCTAssertFalse(app.buttons["Approve…"].exists)
        XCTAssertTrue(app.buttons["Open on GitHub"].exists)
        app.buttons["Comment…"].click()
        expectText("You can leave feedback while this pull request is a draft.")
        XCTAssertFalse(app.popovers.buttons["Approve"].exists)
        XCTAssertFalse(app.popovers.buttons["Request changes"].exists)
    }

    func testSlowConversationCanBeLeftAndARequestFailureCanBeRetried() throws {
        let route = "/repos/example/review/issues/42/comments||1"
        try writePages { _ in
            [route: ["body": ["message": "Conversation unavailable"], "status": 503, "delayMilliseconds": 5_000]]
        }
        openPR()
        clickVisible(app.buttons["Conversation"])
        app.buttons["Files changed"].click()
        expectText("Sources/Alpha.swift")
        openActions()
        XCTAssertTrue(app.buttons["Approve…"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])

        clickVisible(app.buttons["Conversation"])
        expectText("GitHub returned 503. Conversation unavailable")
        try writePages { _ in [:] }
        clickVisible(app.buttons["Reload"])
        expectText("First comment")
        try assertNoHangs()
    }

    func testLargeConversationKeepsRepliesAndLongMessagesBounded() throws {
        try writePages { _ in
            let root: [String: Any] = ["id": 3, "user": ["login": "author"], "body": "Thread for large review",
                                       "path": "Sources/Alpha.swift", "line": 25, "diff_hunk": "@@ -24 +24 @@\n-old()\n+new()"]
            let replies: [[String: Any]] = (0..<180).map { index in
                ["id": 100 + index, "user": ["login": "author"], "path": "Sources/Alpha.swift",
                 "in_reply_to_id": 3, "body": "Reply number \(index)"]
            }
            let long = "Long review message\n" + String(repeating: "**Detail** with `inline code`.\n", count: 1_200)
            let conversation: [[String: Any]] = (0..<400).map { index in
                ["id": 1_000 + index, "user": ["login": "reviewer"], "body": index == 0 ? long : "Discussion \(index)"]
            }
            let inline = "/repos/example/review/pulls/42/comments||"
            var pages: [String: Any] = [
                inline + "1": ["body": [root] + Array(replies.prefix(99)),
                                "headers": ["Link": "<https://api.github.com/next>; rel=\"next\""]],
                inline + "2": ["body": Array(replies.dropFirst(99))],
            ]
            for page in 0..<4 {
                var response: [String: Any] = ["body": Array(conversation[(page * 100)..<((page + 1) * 100)])]
                if page < 3 { response["headers"] = ["Link": "<https://api.github.com/next>; rel=\"next\""] }
                pages["/repos/example/review/issues/42/comments||\(page + 1)"] = response
            }
            return pages
        }
        openPR()
        clickVisible(app.buttons["Conversation"])
        expectText("Threads 1–25 of 401")
        expectText("Thread for large review")
        expectText("Reply number 3")
        XCTAssertFalse(app.staticTexts["Reply number 4"].exists)
        app.scrollViews["pull-request-conversation"].scroll(byDeltaX: 0, deltaY: -180)
        clickVisible(app.links["Show 12 more replies"])
        expectText("Reply number 4")

        clickVisible(app.buttons["Latest threads"])
        expectText("Discussion 399")
        XCTAssertFalse(app.staticTexts["Thread for large review"].exists)
        clickVisible(app.buttons["Previous threads"])
        expectText("Threads 376–400 of 401")
        expectText("Discussion 374")
        clickVisible(app.buttons["Next threads"])
        expectText("Discussion 399")

        clickVisible(app.buttons["Files changed"])
        expectText("Sources/Alpha.swift")
        clickVisible(app.buttons["Conversation"])
        expectText("Discussion 399")
        clickVisible(app.buttons["First threads"])
        expectText("Thread for large review")
        try assertNoHangs()
    }

    func testExpandedCodePagesWhileReadingReviewComments() throws {
        try writePages { _ in
            let lines = (1...60).map { "+let value\($0) = \($0)" }.joined(separator: "\n")
            let comment: [String: Any] = [
                "id": 3, "user": ["login": "author"], "path": "Sources/Alpha.swift", "line": 60,
                "body": "Check the last assignment.", "diff_hunk": "@@ -0,0 +1,60 @@\n" + lines
            ]
            return ["/repos/example/review/pulls/42/comments||1": ["body": [comment]]]
        }
        openPR()
        clickVisible(app.buttons["Conversation"])
        expectText("Check the last assignment.")
        let conversation = app.scrollViews["pull-request-conversation"]
        let disclosure = conversation.buttons["Code context"]
        clickVisible(disclosure)
        expectText("let value1 = 1")
        XCTAssertFalse(app.staticTexts["let value32 = 32"].exists)
        clickVisible(app.buttons["Next patch page"])
        expectText("let value32 = 32")
        conversation.scroll(byDeltaX: 0, deltaY: -900)
        expectText("let value60 = 60")
        expectText("Check the last assignment.")
        conversation.scroll(byDeltaX: 0, deltaY: 900)
        clickVisible(app.buttons["Previous patch page"])
        expectText("let value31 = 31")
        clickVisible(disclosure)
        XCTAssertTrue(app.buttons["Next patch page"].waitForNonExistence(timeout: 5))
        expectText("Check the last assignment.")
        try assertNoHangs()
    }

    func testPullWithManyFolders() throws {
        try writePages { data in
            let files = try XCTUnwrap(data["files"] as? [[String: Any]])
            let generated = (0..<3_000).map { index in
                var file = files[1]
                file["filename"] = "Sources/Module\(index)/Generated/Output.swift"
                return file
            }
            return ["/repos/example/review/pulls/42/files||1": ["body": generated]]
        }
        launch()
        openPullRequestsWithList()
        expectText("Sources/Module0/Generated/Output.swift")
        clickVisible(app.buttons["Next unreviewed"])
        expectText("Sources/Module1/Generated/Output.swift")
        try assertNoHangs()
    }

    func testLargePullDescriptionWhenOpeningFiles() throws {
        try writePages { data in
            var pull = try XCTUnwrap(data["pull"] as? [String: Any])
            let row = "| Dependency | Current | Target | Status | Source | Owner |\n"
            let rule = "| --- | --- | --- | --- | --- | --- |\n"
            let details = "| **Library** | 11.1 | 11.2 | Passing | Framework | Team |\n"
            pull["body"] = "## Release checklist\n\n" + row + rule + String(repeating: details, count: 500)
            return ["/repos/example/review/pulls/42||1": ["body": pull]]
        }
        openPR()
        clickVisible(app.buttons["Sources/Bravo.swift"])
        expectText("struct Bravo {}")
        clickVisible(app.buttons["Conversation"])
        XCTAssertTrue(app.buttons["Show full description & checklist"].waitForExistence(timeout: 10))
        // Read the actual visible preview. A macOS heading may expose the
        // original label or the uppercased title as its value.
        let feed = try app.scrollViews["pull-request-conversation"].snapshot()
        func showsHeading(_ item: XCUIElementSnapshot) -> Bool {
            let texts = [item.label, item.value as? String ?? ""]
            if item.frame.intersects(feed.frame),
               texts.contains(where: { $0.localizedCaseInsensitiveCompare("Release checklist") == .orderedSame }) {
                return true
            }
            return item.children.contains(where: showsHeading)
        }
        XCTAssertTrue(showsHeading(feed))
        clickVisible(app.buttons["Files changed"])
        expectText("struct Bravo {}")
        try assertNoHangs()
    }

    func testLargePatchAndMissingPatchAreBothNavigable() throws {
        try writePages { data in
            var files = try XCTUnwrap(data["files"] as? [[String: Any]])
            let generated = String(repeating: "x", count: 40_000)
            files[0]["patch"] = "@@ -0,0 +1,2 @@\n+let buffer = \"\(generated)\"\n+let finished = true"
            files[1].removeValue(forKey: "patch")
            return ["/repos/example/review/pulls/42/files||1": ["body": files]]
        }
        openPR()
        clickVisible(app.buttons["Next patch page"])
        expectText("let finished = true")
        clickVisible(app.buttons["Sources/Bravo.swift"])
        expectText("No text diff")
        clickVisible(app.buttons["Sources/Charlie.swift"])
        expectText("struct Charlie {}")
    }

    func testPaginationIncludesFilesFromTheSecondPage() throws {
        try writePages { data in
            let files = try XCTUnwrap(data["files"] as? [[String: Any]])
            let route = "/repos/example/review/pulls/42/files||"
            return [
                route + "1": ["body": Array(files.prefix(2)), "headers": ["Link": "<https://api.github.com/next>; rel=\"next\""]],
                route + "2": ["body": Array(files.suffix(1))]
            ]
        }
        openPR()
        clickVisible(app.buttons["Sources/Charlie.swift"])
        expectText("Sources/Charlie.swift")
        clickVisible(app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
    }

    func testDeniedInboxRecoversAfterRefresh() throws {
        try writePages { _ in
            ["/repos/example/review/pulls|open|1": ["body": ["message": "Access denied"], "status": 403]]
        }
        launch()
        openPullRequestsWithList()
        expectText("Couldn’t load pull requests")
        expectText("GitHub returned 403. Access denied\nCheck the token’s repository access and organization approval.")
        XCTAssertTrue(app.buttons["Retry"].exists)
        try writePages { _ in [:] }
        clickVisible(app.buttons["Refresh pull requests"])
        expectText("0 of 3 reviewed")
    }

    func testClosedInboxThenOpenRestoresSelection() throws {
        try writePages { data in
            let first = try XCTUnwrap(data["pull"] as? [String: Any])
            var other = first
            other["number"] = 88
            other["title"] = "Second review"
            return [
                "/repos/example/review/pulls|open|1": ["body": [first, other]],
                "/repos/example/review/pulls/88||1": ["body": other],
                "/repos/example/review/pulls/88/files||1": ["body": try XCTUnwrap(data["files"])]
            ]
        }
        openPR()
        clickVisible(app.buttons["pull-request-42"])
        app.typeKey(.downArrow, modifierFlags: [])
        expectText("Second review")
        clickVisible(app.radioButtons["Closed"])
        expectText("No closed pull requests")
        expectText("Select a pull request")
        clickVisible(app.radioButtons["Open"])
        expectText("Second review")
        expectText("0 of 3 reviewed")
    }

    func testScrollingLoadsTheNextPageOfPullRequests() throws {
        let route = "/repos/example/review/pulls|open|"
        try writePages { data in
            let first = try XCTUnwrap(data["pull"] as? [String: Any])
            func pull(_ number: Int) -> [String: Any] {
                var row = first
                row["number"] = number
                row["title"] = "Queued review \(number)"
                return row
            }
            return [
                route + "1": ["body": [first] + (43...71).map(pull), "headers": morePages],
                route + "2": ["body": [pull(72)], "markStarted": true]
            ]
        }
        openPR()
        XCTAssertFalse(FileManager.default.fileExists(atPath: requestStarted.path))
        let inbox = app.scrollViews["pull-request-inbox"]
        inbox.scroll(byDeltaX: 0, deltaY: -5_000)
        waitForInboxRequest()
        inbox.scroll(byDeltaX: 0, deltaY: -500)
        XCTAssertTrue(app.buttons["pull-request-72"].waitForExistence(timeout: 5))
        expectText("0 of 3 reviewed")
    }

    func testRefreshKeepsSecondPageSelectionAndRetriesTheFailedPage() throws {
        let route = "/repos/example/review/pulls|open|"
        func updatePageTwo(title: String, options: [String: Any] = [:], firstPageFails: Bool = false) throws {
            try writePages { data in
                let first = try XCTUnwrap(data["pull"] as? [String: Any])
                var selected = first
                selected["number"] = 88
                selected["title"] = title
                let additionalRows = (89...101).map { number -> [String: Any] in
                    var row = first
                    row["number"] = number
                    row["title"] = "Queued review \(number)"
                    return row
                }
                let firstPage: [String: Any] = firstPageFails
                    ? ["body": ["message": "Retry must use page two"], "status": 503]
                    : ["body": [first], "headers": morePages]
                return [
                    route + "1": firstPage,
                    route + "2": options.merging(["body": [selected] + additionalRows]) { option, _ in option },
                    "/repos/example/review/pulls/88||1": ["body": selected],
                    "/repos/example/review/pulls/88/files||1": ["body": try XCTUnwrap(data["files"])]
                ]
            }
        }

        try updatePageTwo(title: "Second page review")
        openPR()
        chooseReviewFilter("No review from me")
        let selected = app.buttons["pull-request-88"]
        clickVisible(selected)
        expectText("Second page review")
        let inbox = app.scrollViews["pull-request-inbox"]
        inbox.scroll(byDeltaX: 0, deltaY: -100)
        XCTAssertTrue(inbox.frame.intersects(selected.frame))
        let beforeRefresh = selected.frame.minY

        try updatePageTwo(title: "Updated second page review",
                          options: ["markStarted": true, "delayMilliseconds": 4_000])
        clickVisible(app.buttons["Refresh pull requests"])
        waitForInboxRequest()
        XCTAssertTrue(selected.exists)
        expectText("0 of 3 reviewed")
        let refreshed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Updated second page review"),
                                                  object: selected)
        XCTAssertEqual(XCTWaiter.wait(for: [refreshed], timeout: 8), .completed)
        expectText("Updated second page review")
        XCTAssertTrue(inbox.frame.intersects(selected.frame))
        XCTAssertLessThan(abs(selected.frame.minY - beforeRefresh), selected.frame.height)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "My review").firstMatch.value as? String,
                       "No review from me")

        try updatePageTwo(title: "Updated second page review", options: ["body": ["message": "Page two unavailable"], "status": 503])
        clickVisible(app.buttons["Refresh pull requests"])
        // The boundary is below the loaded rows.
        inbox.scroll(byDeltaX: 0, deltaY: -2_000)
        expectText("Couldn’t load more pull requests")
        XCTAssertTrue(app.buttons["pull-request-101"].exists)
        expectText("Updated second page review")
        try updatePageTwo(title: "Recovered second page review", firstPageFails: true)
        clickVisible(app.buttons["Retry"])
        let recovered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Recovered second page review"),
                                                  object: selected)
        XCTAssertEqual(XCTWaiter.wait(for: [recovered], timeout: 8), .completed)
        XCTAssertTrue(inbox.frame.intersects(selected.frame))
        expectText("0 of 3 reviewed")
    }

    func testSupersededSearchCannotChangeConfirmedSelection() throws {
        let delay: TimeInterval = 10
        try writePages { data in
            let first = try XCTUnwrap(data["pull"] as? [String: Any])
            let search = "/search/issues||1|repo:example/review is:pr is:open "
            return [
                search + "author:author": ["body": ["items": [first]], "markStarted": true, "delayMilliseconds": Int(delay * 1_000)],
                search + "author:octavia": ["body": ["items": []]]
            ]
        }

        openPR()
        let search = app.textFields["Search pull requests"]
        enter("@author", in: search)
        waitForInboxRequest()
        expectText("0 of 3 reviewed")
        enter("@octavia", in: search)
        let staleResponse = try delayedResponseDeadline(delay)
        XCTAssertGreaterThan(staleResponse.timeIntervalSinceNow, 0)
        expectText("No matching pull requests")
        expectText("Pull request #42 is no longer in these results")
        XCTAssertFalse(app.staticTexts["0 of 3 reviewed"].exists)
        assertRowStaysAbsent(42, through: staleResponse)
        XCTAssertEqual(search.value as? String, "@octavia")
        clickVisible(app.links["Clear Search and Filters"])
        XCTAssertTrue(app.buttons["pull-request-42"].waitForExistence(timeout: 8))
    }

    func testAccountSwitchIgnoresAPendingInboxPage() throws {
        openPR()
        XCTAssertTrue(app.buttons["pull-request-actions"].waitForExistence(timeout: 8))
        let delay: TimeInterval = 20
        let route = "/repos/example/review/pulls|open|1"
        try writePages { data in
            var stale = try XCTUnwrap(data["pull"] as? [String: Any])
            stale["number"] = 77
            stale["title"] = "Previous account result"
            return [route: ["body": [stale], "markStarted": true, "delayMilliseconds": Int(delay * 1_000)]]
        }
        clickVisible(app.buttons["Refresh pull requests"])
        waitForInboxRequest()
        expectText("0 of 3 reviewed")

        try writePages { data in
            var replacement = try XCTUnwrap(data["pull"] as? [String: Any])
            replacement["number"] = 88
            replacement["title"] = "New account result"
            return [
                "/user||1": ["body": ["login": "new-reviewer"]],
                "/graphql/actions||88": ["body": ["data": ["repository": [
                    "viewerPermission": "READ", "pullRequest": ["viewerCanClose": false, "viewerDidAuthor": true]
                ]]]],
                route: ["body": [replacement]],
                "/repos/example/review/pulls/88||1": ["body": replacement],
                "/repos/example/review/pulls/88/files||1": ["body": try XCTUnwrap(data["files"])]
            ]
        }
        clickVisible(app.buttons["pull-request-account"])
        clickVisible(app.buttons["Replace token…"])
        enter("test-account-token", in: app.secureTextFields["Personal access token"])
        clickVisible(app.buttons["Save token"])
        expectText("new-reviewer")
        clickVisible(app.buttons["Done"])
        let staleResponse = try delayedResponseDeadline(delay)
        XCTAssertGreaterThan(staleResponse.timeIntervalSinceNow, 0, "Switch accounts while the first request is still pending")
        let workspace = app.windows["main"]
        let detail = workspace.staticTexts["New account result"]
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        XCTAssertFalse(workspace.buttons["pull-request-42"].exists)
        checkReadOnlyActions()
        assertRowStaysAbsent(77, through: staleResponse)
        XCTAssertTrue(detail.exists)
        XCTAssertTrue(workspace.buttons["pull-request-actions"].exists)
        checkReadOnlyActions()
    }

    private func delayedResponseDeadline(_ delay: TimeInterval) throws -> Date {
        let started = try XCTUnwrap(requestStarted.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        return started.addingTimeInterval(delay)
    }

    private func assertRowStaysAbsent(_ number: Int, through deadline: Date) {
        let unexpected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true"),
                                                   object: app.buttons["pull-request-\(number)"])
        unexpected.isInverted = true
        let timeout = max(1, deadline.timeIntervalSinceNow + 1)
        XCTAssertEqual(XCTWaiter.wait(for: [unexpected], timeout: timeout), .completed)
    }

    func testPersonalReviewIsIsolatedBetweenAccounts() throws {
        openPR()
        clickVisible(app.buttons["Sources/Bravo.swift"])
        clickVisible(app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
        app.terminate()
        app.launchEnvironment["TRUGIT_FIXTURE_LOGIN"] = "other-" + repository.root.lastPathComponent
        openPR()
        clickVisible(app.buttons["Sources/Bravo.swift"])
        XCTAssertEqual(app.buttons["Sources/Bravo.swift"].value as? String, "Added, Unreviewed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
    }

    func testMarkingIsPrivateAndChangedFileReturnsToQueue() throws {
        openPR()
        clickVisible(app.buttons["Sources/Bravo.swift"])
        clickVisible(app.buttons["Next unreviewed"])
        expectText("1 of 3 reviewed")
        expectText("Sources/Charlie.swift")
        let content = try String(contentsOf: fixture, encoding: .utf8)
        try content.replacingOccurrences(of: "\"bbb\"", with: "\"new-blob\"").write(to: fixture, atomically: true, encoding: .utf8)
        clickVisible(app.buttons["Refresh pull requests"])
        expectText("0 of 3 reviewed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
    }
}

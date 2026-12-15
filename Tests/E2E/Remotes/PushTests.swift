import XCTest

final class PushTests: TruGitUITestCase {
    func testCommandPalettePushAndPullUseConfiguredUpstream() throws {
        let remote = try trackedRemote()
        let original = try repository.git("rev-parse", "HEAD")
        try repository.git("push", "-u", "origin", "main:release")
        try repository.git("commit", "--allow-empty", "-m", "Outgoing change")
        let outgoing = try repository.git("rev-parse", "HEAD")
        launch()
        expectFetchStatus("Remotes fetched")

        let search = app.textFields["workspace-command-search"]
        app.typeKey("k", modifierFlags: .command)
        enter("push", in: search)
        XCTAssertEqual(app.buttons["Push"].firstMatch.value as? String, "Force with lease · main → origin/release")
        search.typeKey(.return, modifierFlags: [])
        expectSuccess("Pushed origin/release")
        expectGit(outgoing, ["--git-dir", remote.path, "rev-parse", "refs/heads/release"])
        expectGit(original, ["--git-dir", remote.path, "rev-parse", "refs/heads/main"])

        let peer = repository.root.appendingPathComponent(".git/peer").path
        try repository.git("clone", "-b", "release", remote.path, peer)
        try repository.git("-C", peer, "commit", "--allow-empty", "-m", "Incoming change")
        try repository.git("-C", peer, "push")
        let incoming = try repository.git("-C", peer, "rev-parse", "HEAD")
        app.typeKey("k", modifierFlags: .command)
        enter("pull", in: search)
        XCTAssertEqual(app.buttons["Pull"].firstMatch.value as? String, "Fast-forward · origin/release → main")
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Pull command and upstream"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        search.typeKey(.return, modifierFlags: [])
        expectSuccess("Pulled changes into main")
        expectGit(incoming, ["rev-parse", "HEAD"])
    }

    func testCommandPaletteDisabledPullAndFirstPublish() throws {
        let remote = repository.root.appendingPathComponent(".git/remote.git")
        try repository.git("init", "--bare", "-b", "main", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        launch()
        expectFetchStatus("Remotes fetched")
        app.typeKey("k", modifierFlags: .command)
        let search = app.textFields["workspace-command-search"]
        enter("pull", in: search)
        let pull = app.buttons["Pull"].firstMatch
        XCTAssertFalse(pull.isEnabled)
        XCTAssertEqual(pull.value as? String, "No upstream for main")
        search.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(search.exists)
        enter("git push", in: search)
        XCTAssertEqual(app.buttons["Push"].firstMatch.value as? String, "Publish · main → origin/main")
        search.typeKey(.return, modifierFlags: [])
        expectSuccess("Published main to origin")
        expectGit("origin/main", ["rev-parse", "--abbrev-ref", "@{upstream}"])
        expectGit(try repository.git("rev-parse", "HEAD"), ["--git-dir", remote.path, "rev-parse", "refs/heads/main"])
    }

    func testFirstPushPublishesBranchAndShowsSuccess() throws {
        let remote = repository.root.appendingPathComponent(".git/test-remote.git")
        try repository.git("init", "--bare", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        launch()

        clickVisible(app.buttons["Push"])
        expectSuccess("Published main to origin")
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "refs/heads/main"),
                       try repository.git("rev-parse", "HEAD"))
    }

    private func trackedRemote() throws -> URL {
        let remote = repository.root.appendingPathComponent(".git/remote.git")
        try repository.git("init", "--bare", "-b", "main", remote.path)
        try repository.git("remote", "add", "origin", remote.path)
        try repository.git("push", "-u", "origin", "main")
        return remote
    }

    func testFetchAndPullAdvanceTrackingThenCheckedOutBranch() throws {
        let remote = try trackedRemote()
        let clone = repository.root.appendingPathComponent(".git/peer").path
        try repository.git("clone", remote.path, clone)
        app.launchArguments += ["-historyBranchTagWidth", "0"]
        launch()
        expectFetchStatus("Remotes fetched")
        let graph = app.tables.firstMatch
        let local = graph.buttons["main, checked-out local branch"]
        let ghost = graph.buttons["main is behind origin/main"]
        XCTAssertTrue(local.waitForExistence(timeout: 10))
        XCTAssertFalse(ghost.exists)
        try repository.git("-C", clone, "switch", "-c", "topic")
        try repository.git("-C", clone, "commit", "--allow-empty", "-m", "Incoming change")
        try repository.git("-C", clone, "switch", "main")
        try repository.git("-C", clone, "merge", "--no-ff", "-m", "Merge topic into main", "topic")
        try repository.git("-C", clone, "push")
        let incoming = try repository.git("-C", clone, "rev-parse", "HEAD")
        let old = try repository.git("rev-parse", "HEAD")
        performRepositoryAction("Fetch All Remotes")
        expectSuccess("Fetch succeeded")
        expectGit(incoming, ["rev-parse", "origin/main"])
        XCTAssertEqual(try repository.git("rev-parse", "HEAD"), old)
        XCTAssertTrue(ghost.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(local.frame.midY, ghost.frame.midY)
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Upstream ghost and checked-out branch"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        clickVisible(ghost)
        expectText("commit:  " + String(incoming.prefix(7)))
        clickVisible(local)
        expectText("commit:  " + String(old.prefix(7)))
        clickVisible(app.buttons["Pull"])
        expectSuccess("Pulled changes into main")
        expectGit(incoming, ["rev-parse", "HEAD"])
        XCTAssertTrue(ghost.waitForNonExistence(timeout: 5))
        clickVisible(local)
        expectText("commit:  " + String(incoming.prefix(7)))
    }

    func testGhostsMarkTheUpstreamTipsOfOtherBehindBranches() throws {
        _ = try trackedRemote()
        let base = try repository.git("rev-parse", "HEAD")
        let tree = try repository.git("rev-parse", "HEAD^{tree}")
        let releaseFirst = try repository.git("commit-tree", tree, "-p", base, "-m", "First incoming release")
        let releaseTip = try repository.git("commit-tree", tree, "-p", releaseFirst, "-m", "Incoming release tip")
        let featureTip = try repository.git("commit-tree", tree, "-p", base, "-m", "Incoming feature tip")
        let localTip = try repository.git("commit-tree", tree, "-p", base, "-m", "Local only change")
        try repository.git("push", "origin", releaseTip + ":refs/heads/release", featureTip + ":refs/heads/feature")
        try repository.git("branch", "--track", "release", "origin/release")
        try repository.git("branch", "--track", "team/mirror", "origin/release")
        try repository.git("branch", "--track", "feature", "origin/feature")
        try repository.git("branch", "--track", "ahead", "origin/main")
        try repository.git("update-ref", "refs/heads/release", base)
        try repository.git("update-ref", "refs/heads/team/mirror", base)
        try repository.git("update-ref", "refs/heads/feature", localTip)
        try repository.git("update-ref", "refs/heads/ahead", localTip)
        app.launchArguments += ["-historyBranchTagWidth", "300"]
        launch()

        let graph = app.tables["Commit history"]
        let release = graph.tableRows.containing(.staticText, identifier: "Incoming release tip").firstMatch
        let feature = graph.tableRows.containing(.staticText, identifier: "Incoming feature tip").firstMatch
        let releaseGhost = release.buttons["release is behind origin/release"]
        let mirrorGhost = release.buttons["team/mirror is behind origin/release"]
        let featureGhost = feature.buttons["feature is behind origin/feature"]
        XCTAssertTrue(releaseGhost.waitForExistence(timeout: 10))
        XCTAssertTrue(mirrorGhost.exists)
        XCTAssertTrue(featureGhost.exists)
        XCTAssertEqual(releaseGhost.value as? String, "2 commits behind")
        XCTAssertEqual(featureGhost.value as? String, "1 commit behind")
        XCTAssertFalse(graph.buttons["main is behind origin/main"].exists)
        XCTAssertFalse(graph.buttons["ahead is behind origin/main"].exists)
        XCTAssertFalse(app.buttons["Show upstream for ahead"].exists)
        let folder = app.buttons["branch-folder-team"]
        clickVisible(folder)
        XCTAssertEqual(folder.value as? String, "Collapsed, 1 branch behind")

        let sidebarFeature = app.buttons["feature, Local"].firstMatch
        XCTAssertEqual(sidebarFeature.value as? String, "1 commit behind origin/feature")
        clickVisible(app.buttons["Show upstream for feature"])
        expectText("commit:  " + String(featureTip.prefix(7)))
        XCTAssertEqual(try repository.git("branch", "--show-current"), "main")

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Behind counts at local and upstream branch tips"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testOpeningRepositoryFetchesWithoutBlockingWorkspace() throws {
        let remote = try trackedRemote()
        let gitFolder = remote.deletingLastPathComponent()
        let peer = gitFolder.appendingPathComponent("peer").path
        try repository.git("clone", remote.path, peer)
        try repository.git("-C", peer, "commit", "--allow-empty", "-m", "Background arrival")
        try repository.git("-C", peer, "push")
        let incoming = try repository.git("-C", peer, "rev-parse", "HEAD")
        let old = try repository.git("rev-parse", "HEAD")
        try repository.write("notes.txt", "Work in progress")
        let changes = try repository.git("status", "--porcelain")

        let release = gitFolder.appendingPathComponent("allow-fetch")
        let delay = """
        for attempt in $(seq 1 150); do
            if test -f "$1/../allow-fetch"; then exec /usr/bin/git-upload-pack "$@"; fi
            sleep 0.2
        done
        exit 1
        """
        try repository.git("config", "remote.origin.uploadpack", "/bin/sh -c '\(delay)' upload-pack")

        launch()
        expectFetchStatus("Fetching remotes…")
        XCTAssertEqual(try repository.git("rev-parse", "origin/main"), old)
        clickVisible(app.buttons["Command Palette"])
        XCTAssertTrue(app.textFields["workspace-command-search"].exists)
        app.typeKey(.escape, modifierFlags: [])
        clickVisible(app.buttons["notes.txt, Untracked"])
        expectText("Work in progress")

        try Data().write(to: release)
        expectFetchStatus("Remotes fetched")
        expectGit(incoming, ["rev-parse", "origin/main"])
        XCTAssertTrue(app.buttons["Back to changed files"].exists)
        expectText("Work in progress")
        XCTAssertEqual(try repository.git("rev-parse", "HEAD"), old)
        XCTAssertEqual(try repository.git("status", "--porcelain"), changes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: gitFolder.appendingPathComponent("FETCH_HEAD").path))
    }

    func testToolbarPushRewindsDifferentlyNamedUpstreamWithoutConfirmation() throws {
        let remote = try trackedRemote()
        let original = try repository.git("rev-parse", "HEAD")
        try repository.git("commit", "--allow-empty", "-m", "Published commit to rewind")
        try repository.git("push", "--set-upstream", "origin", "main:release")
        try repository.git("reset", "--hard", original)
        launch()
        expectFetchStatus("Remotes fetched")

        clickVisible(app.buttons["Push"].firstMatch)
        expectSuccess("Pushed origin/release")
        XCTAssertFalse(app.sheets.firstMatch.exists)
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "refs/heads/release"), original)
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "refs/heads/main"), original)
    }

    func testToolbarPushAndRetryKeepTheOriginalLease() throws {
        let remote = try trackedRemote()
        let peer = repository.root.appendingPathComponent(".git/peer").path
        let local = try repository.git("rev-parse", "HEAD")
        try repository.git("clone", remote.path, peer)
        launch()
        expectFetchStatus("Remotes fetched")
        expectGit(local, ["rev-parse", "origin/main"])

        try repository.git("-C", peer, "commit", "--allow-empty", "-m", "Unseen remote commit")
        try repository.git("-C", peer, "push")
        let incoming = try repository.git("-C", peer, "rev-parse", "HEAD")

        clickVisible(app.buttons["Push"].firstMatch)
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(app.sheets.firstMatch.exists)
        clickVisible(app.buttons["Show details"])
        let staleLease = app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", "stale info", "stale info")).firstMatch
        XCTAssertTrue(staleLease.waitForExistence(timeout: 5))

        performRepositoryAction("Fetch All Remotes")
        expectGit(incoming, ["rev-parse", "origin/main"])
        clickVisible(retry)
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "refs/heads/main"), incoming)
        XCTAssertEqual(try repository.git("rev-parse", "HEAD"), local)
    }

    private func expectFetchStatus(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let status = app.descendants(matching: .any).matching(identifier: "repository-fetch-status")
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "Missing fetch status: " + text, file: file, line: line)
    }

    func testCombinedCommitCanSetUpItsFirstRemote() throws {
        let remote = repository.root.appendingPathComponent(".git/destination.git")
        try repository.git("init", "--bare", remote.path)
        try repository.write("new.txt", "publish")
        try repository.git("add", "new.txt")
        app.launchArguments += ["-commitButtonAction", "commitAndPush"]
        launch()
        enter("First publication", in: app.textFields["Commit summary"])
        clickVisible(app.buttons["Commit and Push"])
        let submit = app.sheets.buttons["Commit and Push"]
        XCTAssertFalse(submit.isEnabled)
        enter(remote.path, in: app.textFields["Repository URL or absolute path"])
        clickVisible(submit)
        expectSuccess("Committed and pushed changes")
        expectGit("First publication", ["log", "-1", "--format=%s"])
        XCTAssertEqual(try repository.git("remote", "get-url", "origin"), remote.path)
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "show", "main:new.txt"), "publish")
    }

    private func holdPush(to remote: URL) throws -> URL {
        let release = remote.appendingPathComponent("allow-push")
        let delay = """
        for attempt in $(seq 1 150); do
            if test -f "$1/allow-push"; then exec /usr/bin/git receive-pack "$1"; fi
            /bin/sleep 0.1
        done
        exit 1
        """
        try repository.git("config", "remote.origin.receivepack", "/bin/sh -c '\(delay)' receive-pack")
        return release
    }

    func testPalettePushShowsOnlyPushInProgressUntilGitFinishes() throws {
        let remote = try trackedRemote()
        let release = try holdPush(to: remote)
        defer { try? Data().write(to: release) }
        try repository.git("commit", "--allow-empty", "-m", "Glimmer test")
        launch()
        expectFetchStatus("Remotes fetched")
        app.typeKey("k", modifierFlags: .command)
        let search = app.textFields["workspace-command-search"]
        enter("push", in: search)
        search.typeKey(.return, modifierFlags: [])

        let push = app.buttons["Push"].firstMatch
        let working = NSPredicate(format: "value == %@", "Pushing…")
        let started = XCTNSPredicateExpectation(predicate: working, object: push)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 5), .completed)
        XCTAssertFalse(push.isEnabled)
        XCTAssertNotEqual(app.buttons["Pull"].firstMatch.value as? String, "Pulling…")
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Push from command palette while Git is running"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try Data().write(to: release)
        expectSuccess("Pushed origin/main")
        XCTAssertTrue(push.isEnabled)
        XCTAssertNotEqual(push.value as? String, "Pushing…")
    }

    func testTabToCommitAndPushShowsProgressUntilPushCompletes() throws {
        let remote = try trackedRemote()
        let before = try repository.git("rev-parse", "HEAD")
        let release = try holdPush(to: remote)
        defer { try? Data().write(to: release) }
        try repository.write("keyboard.txt", "published by keyboard")
        try repository.git("add", "keyboard.txt")

        app.launchArguments += ["-commitButtonAction", "commitAndPush"]
        launch()
        let summary = app.textFields["Commit summary"]
        let description = app.descendants(matching: .any).matching(identifier: "commit-description").firstMatch
        let primary = app.buttons["commit-primary-action"]
        enter("Keyboard submission", in: summary)
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("Description entered by keyboard")
        XCTAssertEqual(description.value as? String, "Description entered by keyboard")
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.tab, modifierFlags: .shift)
        app.typeKey("a", modifierFlags: .command)
        app.typeText("Description edited after Shift-Tab")
        XCTAssertEqual(description.value as? String, "Description edited after Shift-Tab")
        app.typeKey(.tab, modifierFlags: [])
        let focus = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        focus.name = "Commit and Push with keyboard focus"
        focus.lifetime = .keepAlways
        add(focus)
        app.typeKey(.return, modifierFlags: [])

        expectGit("Keyboard submission", ["log", "-1", "--format=%s"])
        XCTAssertEqual(primary.label, "Committing and pushing…")
        XCTAssertFalse(primary.isEnabled)
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "main"), before)

        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Commit and Push while Git is running"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try Data().write(to: release)
        expectSuccess("Committed and pushed changes")
        XCTAssertEqual(try repository.git("log", "-1", "--format=%b"), "Description edited after Shift-Tab")
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "main"), try repository.git("rev-parse", "HEAD"))
    }

    func testCombinedCommitRetryPushesTheSameCommit() throws {
        let remote = try trackedRemote()
        let offline = remote.deletingLastPathComponent().appendingPathComponent("offline.git")
        try FileManager.default.moveItem(at: remote, to: offline)
        try repository.write("notes.txt", "outgoing")
        try repository.git("add", ".")
        app.launchArguments += ["-commitButtonAction", "commitAndPush"]
        launch()
        enter("Locally committed", in: app.textFields["Commit summary"])
        clickVisible(app.buttons["Commit and Push"])
        XCTAssertTrue(app.buttons["Retry"].waitForExistence(timeout: 10))
        let saved = try repository.git("rev-parse", "HEAD")
        XCTAssertEqual(try repository.git("show", "HEAD:notes.txt"), "outgoing")
        XCTAssertNotEqual(try repository.git("--git-dir", offline.path, "rev-parse", "main"), saved)
        try FileManager.default.moveItem(at: offline, to: remote)
        clickVisible(app.buttons["Retry"])
        expectGit(saved, ["--git-dir", remote.path, "rev-parse", "main"])
        XCTAssertEqual(try repository.git("rev-parse", "HEAD"), saved)
        XCTAssertEqual(try repository.git("rev-list", "--count", "HEAD"), "2")
    }

    func testFailedPushCanBeRetriedAfterRemoteReturns() throws {
        let remote = try trackedRemote()
        let offline = remote.deletingLastPathComponent().appendingPathComponent("offline.git")
        try repository.git("commit", "--allow-empty", "-m", "Outgoing")
        try FileManager.default.moveItem(at: remote, to: offline)
        launch()
        clickVisible(app.buttons["Push"])
        let retry = app.buttons["Retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        clickVisible(app.buttons["Show details"])
        XCTAssertTrue(app.buttons["Hide details"].exists)
        try FileManager.default.moveItem(at: offline, to: remote)
        clickVisible(retry)
        expectSuccess("Pushed origin/main")
        XCTAssertEqual(try repository.git("--git-dir", remote.path, "rev-parse", "main"), try repository.git("rev-parse", "HEAD"))
    }
}

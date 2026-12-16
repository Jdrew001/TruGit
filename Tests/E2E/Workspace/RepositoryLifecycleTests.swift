import XCTest

final class RepositoryLifecycleTests: TruGitUITestCase {
    private func openClone() {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Clone Repository…"].click()
        XCTAssertTrue(app.buttons["Clone"].waitForExistence(timeout: 5))
    }

    func testLocalCloneValidatesCollisionAndOpensCorrectCommit() throws {
        launch()
        openClone()
        enter(repository.root.path, in: app.textFields["HTTPS or SSH URL"])
        clickVisible(app.buttons["Clone"])
        expectText("Couldn’t Clone Repository")
        let name = "clone-" + UUID().uuidString
        let destination = repository.root.deletingLastPathComponent().appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: destination) }
        enter(name, in: app.textFields["Folder name"])
        clickVisible(app.buttons["Clone"])
        expectRepository(named: name)
        XCTAssertEqual(try repository.git("-C", destination.path, "rev-parse", "HEAD"), try repository.git("rev-parse", "HEAD"))
        app.typeKey("w", modifierFlags: .command)
        expectRepository(named: repository.root.lastPathComponent)
    }

    func testTextFieldMenuPreservesEditingAndDismissesOutside() {
        launch()
        let filter = app.textFields["Filter branches and tags"]
        enter("main", in: filter)
        filter.typeKey("a", modifierFlags: .command)
        filter.rightClick()
        let copy = appMenuItems["Copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 3))
        XCTAssertTrue(copy.isEnabled)
        captureTheme("Editor context menu")
        clickVisible(app.buttons["workspace-breadcrumb"])
        XCTAssertTrue(copy.waitForNonExistence(timeout: 3))
        let switcher = app.textFields["repository-switcher-search"]
        XCTAssertTrue(switcher.waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(switcher.waitForNonExistence(timeout: 3))
        XCTAssertEqual(filter.value as? String, "main")
    }

    func testContextMenuKeyboardNavigationAndDismissal() {
        app.launchArguments += ["-appTheme", "sonoma-daylight"]
        launch(at: 125)
        let tab = app.buttons["workspace-breadcrumb"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        XCUIElement.perform(withKeyModifiers: .control) { clickVisible(tab) }
        let menu = appMenuItems["Switch Branch"]
        XCTAssertTrue(menu.waitForExistence(timeout: 3))
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.rightArrow, modifierFlags: [])
        let branch = appMenuItems["Show Checked-Out Branch in Graph"]
        XCTAssertTrue(branch.waitForExistence(timeout: 3))
        captureTheme("Branch submenu at 125 percent")
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(branch.waitForNonExistence(timeout: 3))
        XCTAssertTrue(menu.exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(menu.waitForNonExistence(timeout: 3))

        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
        XCTAssertTrue(menu.waitForExistence(timeout: 3))
        app.typeKey("e", modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        clickVisible(app.buttons["Cancel"])
        XCTAssertFalse(menu.exists)
    }

    func testAliasGroupRenameCollapseAndUngroup() {
        launch()
        let tab = app.buttons["workspace-breadcrumb"]
        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.5)).click()
        XCTAssertTrue(app.textFields["repository-switcher-search"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
        clickVisible(appMenuItems["Edit Tab Alias…"])
        enter("My project", in: app.sheets.textFields.firstMatch)
        clickVisible(app.buttons["Save"])
        expectRepository(named: "My project")
        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
        appMenuItems["Move Tab to Group"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).hover()
        clickVisible(appMenuItems["New Group…"])
        enter("QA group", in: app.textFields["Group name"])
        clickVisible(app.buttons["Save"])
        let manager = openTabManager()
        let group = manager.buttons["QA group"]
        let alias = manager.buttons["My project"]
        clickVisible(group)
        XCTAssertFalse(alias.exists)
        clickVisible(group)
        XCTAssertTrue(alias.exists)
        group.rightClick()
        clickVisible(appMenuItems["Rename Group…"])
        enter("Renamed", in: app.textFields["Group name"])
        clickVisible(app.buttons["Save"])
        openTabManager().buttons["Renamed"].rightClick()
        clickVisible(appMenuItems["Ungroup Tabs"])
        app.typeKey(.escape, modifierFlags: [])
        expectRepository(named: "My project")
        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
        clickVisible(appMenuItems["Remove Alias"])
        expectRepository(named: repository.root.lastPathComponent)
    }

    func testAddFolderInitializeAndReopenExistingRepo() throws {
        let name = "empty-" + UUID().uuidString
        let folder = repository.root.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        launch()
        app.typeKey("o", modifierFlags: .command)
        app.typeKey("g", modifierFlags: [.command, .shift])
        app.typeText(folder.path)
        app.typeKey(.return, modifierFlags: [])
        clickVisible(app.buttons["Choose"])
        clickVisible(app.buttons["Initialize Repository"])
        expectRepository(named: name)
        XCTAssertEqual(try repository.git("-C", folder.path, "rev-parse", "--show-toplevel"), folder.path)
        app.typeKey("w", modifierFlags: .command)
        app.typeKey("o", modifierFlags: .command)
        app.typeKey("g", modifierFlags: [.command, .shift])
        app.typeText(folder.path)
        app.typeKey(.return, modifierFlags: [])
        clickVisible(app.buttons["Choose"])
        expectRepository(named: name)
    }

    private func openTabManager() -> XCUIElement {
        clickVisible(app.buttons["workspace-breadcrumb"])
        clickVisible(app.buttons["Manage Tabs"])
        return app.descendants(matching: .any)["repository-tabs-manager"]
    }

    private func expectRepository(named name: String) {
        let breadcrumb = app.buttons["workspace-breadcrumb"]
        let match = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", name), object: breadcrumb)
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 10), .completed)
    }
}

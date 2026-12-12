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

    func testAliasGroupRenameCollapseAndUngroup() {
        launch()
        let tab = app.buttons["workspace-breadcrumb"]
        tab.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.5)).click()
        XCTAssertTrue(app.textFields["repository-switcher-search"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        tab.rightClick()
        app.menuItems["Edit Tab Alias…"].click()
        enter("My project", in: app.sheets.textFields.firstMatch)
        clickVisible(app.buttons["Save"])
        expectRepository(named: "My project")
        tab.rightClick()
        app.menuItems["Move Tab to Group"].hover()
        app.menuItems["New Group…"].click()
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
        app.menuItems["Rename Group…"].click()
        enter("Renamed", in: app.textFields["Group name"])
        clickVisible(app.buttons["Save"])
        openTabManager().buttons["Renamed"].rightClick()
        app.menuItems["Ungroup Tabs"].click()
        app.typeKey(.escape, modifierFlags: [])
        expectRepository(named: "My project")
        tab.rightClick()
        app.menuItems["Remove Alias"].click()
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

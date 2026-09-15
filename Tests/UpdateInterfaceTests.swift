// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import XCTest
@testable import SquamiferUpdate

final class UpdateInterfaceTests: XCTestCase {
    private func fixture(source: App.Source = .appStore, remote: String = "2.0", action: App.Update.Action? = nil, notes: String? = nil) -> App {
        let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "Interface Fixture", bundleIdentifier: "fr.squamifer.fixture", fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app"), source: source)
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: source, date: nil, releaseNotes: notes.map { .html(string: $0) }, updateAction: action ?? .external(label: "Mac App Store", block: { _ in XCTFail("Tests must not launch the App Store") }))
        return App(bundle: bundle, update: .success(update), isIgnored: false)
    }
    func testOutdatedAppStoreOffersUpdateWithExplicitDestination() {
        let presentation = UpdateActionPresentation(app: fixture())
        XCTAssertEqual(presentation.action, .update)
        XCTAssertEqual(presentation.title, NSLocalizedString("UpdateAction", comment: ""))
        XCTAssertEqual(presentation.subtitle, String(format: NSLocalizedString("ExternalUpdateActionWithAppName", comment: ""), NSLocalizedString("AppStoreSource", comment: "")))
    }
    func testCurrentAppStoreOpensInstalledAppWithoutUpdateDestination() {
        let presentation = UpdateActionPresentation(app: fixture(remote: "1.0"))
        XCTAssertEqual(presentation.action, .open)
        XCTAssertEqual(presentation.title, NSLocalizedString("OpenAction", comment: ""))
        XCTAssertNil(presentation.subtitle)
    }
    func testUnknownAppStoreStatusDoesNotPromiseUpdate() {
        let app = App(bundle: fixture().bundle, update: nil, isIgnored: false)
        XCTAssertEqual(UpdateActionPresentation(app: app).action, .open)
        XCTAssertNil(UpdateActionPresentation(app: app).subtitle)
    }
    func testCatalogOnlyUpdateDoesNotPromiseInstallation() {
        let presentation = UpdateActionPresentation(app: fixture(source: .homebrew, action: .checkOnly))
        XCTAssertEqual(presentation.action, .open)
        XCTAssertNil(presentation.subtitle)
    }
    func testIntegratedUpdateHasNoExternalDestination() {
        let presentation = UpdateActionPresentation(app: fixture(source: .homebrew, action: .builtIn(block: { _ in XCTFail() })))
        XCTAssertEqual(presentation.action, .update)
        XCTAssertNil(presentation.subtitle)
    }
    func testExternalUpdaterKeepsItsOwnDestination() {
        let presentation = UpdateActionPresentation(app: fixture(source: .sparkle, action: .external(label: "Publisher Updater", block: { _ in XCTFail() })))
        XCTAssertEqual(presentation.action, .update)
        XCTAssertEqual(presentation.subtitle, String(format: NSLocalizedString("ExternalUpdateActionWithAppName", comment: ""), "Publisher Updater"))
    }
    func testExternalHandoffRunsOnlyForIndividualUpdate() {
        var handedOff: URL?
        let bundle = fixture().bundle
        let destination = URL(string: "macappstore://apps.apple.com/app/id12345")!
        let action = App.Update.Action.external(label: "Mac App Store") { selected in
            XCTAssertEqual(selected.identifier, bundle.identifier)
            handedOff = destination
        }
        action.perform(with: bundle, isBulkUpdate: true)
        XCTAssertNil(handedOff)
        action.perform(with: bundle, isBulkUpdate: false)
        XCTAssertEqual(handedOff, destination)
    }
    @MainActor func testDetailTransitionsFromOutdatedAppStoreToCurrentApp() throws {
        let controller = ReleaseNotesViewController()
        controller.display(releaseNotesFor: fixture())
        let button = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "detail.primaryAction" } as? NSButton)
        let destination = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "detail.actionDestination" } as? NSTextField)
        XCTAssertEqual(button.title, NSLocalizedString("UpdateAction", comment: ""))
        XCTAssertFalse(destination.isHidden)
        XCTAssertTrue(destination.stringValue.contains("Mac App Store"))
        XCTAssertTrue(button.accessibilityLabel()?.contains("Mac App Store") == true)
        controller.display(releaseNotesFor: fixture(remote: "1.0"))
        XCTAssertEqual(button.title, NSLocalizedString("OpenAction", comment: ""))
        XCTAssertTrue(destination.isHidden)
        XCTAssertFalse(button.accessibilityLabel()?.contains("Mac App Store") == true)
        controller.display(releaseNotesFor: nil)
        XCTAssertNil(controller.app)
        XCTAssertTrue(button.isHiddenOrHasHiddenAncestor)
    }
    @MainActor func testPrimaryButtonInvokesIntegratedFixtureAction() throws {
        var requested = false
        let controller = ReleaseNotesViewController()
        controller.display(releaseNotesFor: fixture(source: .homebrew, action: .builtIn { _ in requested = true }))
        let button = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "detail.primaryAction" } as? NSButton)
        button.performClick(nil)
        XCTAssertTrue(requested)
        // This closure never enqueues an installer and never writes to the user's operation history.
    }
    @MainActor func testDetailSelectionReplacesReleaseNotesWithInertText() throws {
        let controller = ReleaseNotesViewController()
        controller.display(releaseNotesFor: fixture(notes: "<p>First</p><script>unwanted()</script>"))
        let notes = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? NSTextView }.first)
        XCTAssertEqual(notes.string, "First")
        controller.display(releaseNotesFor: fixture(notes: "<p>Second</p>"))
        XCTAssertEqual(notes.string, "Second")
        controller.display(releaseNotesFor: fixture())
        XCTAssertEqual(notes.string, NSLocalizedString("Design_NoNotes", comment: ""))
    }
    @MainActor func testCustomToolbarButtonFollowsEligibilityChanges() {
        let validator = ToolbarValidator()
        let item = ValidatedToolbarItem(itemIdentifier: .init("fixture.updateAll"))
        let button = NSButton(title: "Update all", target: nil, action: nil)
        item.view = button; item.target = validator
        item.validate()
        XCTAssertFalse(item.isEnabled); XCTAssertFalse(button.isEnabled)
        validator.eligible = true
        item.validate()
        XCTAssertTrue(item.isEnabled); XCTAssertTrue(button.isEnabled)
        validator.eligible = false
        item.validate()
        XCTAssertFalse(button.isEnabled)
    }
    @MainActor private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
}

@MainActor private final class ToolbarValidator: NSObject, NSToolbarItemValidation {
    var eligible = false
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { eligible }
}

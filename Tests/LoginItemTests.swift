// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import ServiceManagement
import XCTest
@testable import SquamiferUpdate

/// Uses a stand-in for macOS: these tests never add a login item to the Mac that runs them.
@MainActor final class LoginItemTests: XCTestCase {
    private final class FakeSystem {
        var status = SMAppService.Status.notRegistered
        var afterRegister = SMAppService.Status.enabled
        var failure: Error?
        var calls: [String] = []
        @MainActor var item: LoginItem {
            LoginItem(status: { self.status }, register: { self.calls.append("register"); self.status = self.afterRegister; if let failure = self.failure { throw failure } },
                      unregister: { self.calls.append("unregister"); if let failure = self.failure { throw failure }; self.status = .notRegistered })
        }
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    /// Controls do not retain their target, so the controller has to outlive each test.
    private var controller: CheckSettingsViewController?
    private func open(_ system: FakeSystem) throws -> (controller: CheckSettingsViewController, box: NSButton, message: NSTextField) {
        let controller = CheckSettingsViewController(loginItem: system.item); let views = descendants(controller.view)
        controller.viewWillAppear(); self.controller = controller
        return (controller, try XCTUnwrap(views.first { $0.identifier?.rawValue == "settings.openAtLogin" } as? NSButton),
                try XCTUnwrap(views.first { $0.identifier?.rawValue == "settings.openAtLoginMessage" } as? NSTextField))
    }

    func testIsOffAndUntouchedUntilTheUserAsks() throws {
        let system = FakeSystem(); let (_, box, message) = try open(system)
        XCTAssertEqual(box.state, .off); XCTAssertEqual(message.stringValue, NSLocalizedString("ChecksLoginHint", comment: "")); XCTAssertEqual(system.calls, [])
    }
    func testCheckboxTurnsOpeningAtLoginOnAndOff() throws {
        let system = FakeSystem(); let (_, box, message) = try open(system)
        box.performClick(nil); XCTAssertEqual(system.status, .enabled); XCTAssertEqual(box.state, .on)
        box.performClick(nil); XCTAssertEqual(system.status, .notRegistered); XCTAssertEqual(box.state, .off)
        XCTAssertEqual(system.calls, ["register", "unregister"]); XCTAssertEqual(message.stringValue, NSLocalizedString("ChecksLoginHint", comment: ""))
    }
    func testMissingApprovalIsExplainedAndNotShownAsActive() throws {
        let system = FakeSystem(); system.afterRegister = .requiresApproval; system.failure = NSError(domain: "denied", code: 1)
        let (_, box, message) = try open(system)
        box.performClick(nil); XCTAssertEqual(box.state, .off)
        XCTAssertEqual(message.stringValue, NSLocalizedString("ChecksLoginApproval", comment: ""))
        // Approved in System Settings, then back to the application.
        system.status = .enabled; NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        XCTAssertEqual(box.state, .on); XCTAssertEqual(message.stringValue, NSLocalizedString("ChecksLoginHint", comment: "")); 
    }
    func testFailureLeavesTheRealStateVisible() throws {
        let system = FakeSystem(); system.status = .enabled; system.failure = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Refused"])
        let (_, box, message) = try open(system)
        XCTAssertEqual(box.state, .on); box.performClick(nil)
        XCTAssertEqual(box.state, .on); XCTAssertEqual(message.stringValue, "Refused")
    }
    func testOnlyALoginLaunchIsRecognized() {
        func event(_ id: some BinaryInteger, _ reason: UInt32?) -> NSAppleEventDescriptor {
            let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(id), targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
            if let reason { event.setParam(NSAppleEventDescriptor(enumCode: reason), forKeyword: AEKeyword(keyAEPropData)) }
            return event
        }
        XCTAssertTrue(LoginItem.opened(by: event(kAEOpenApplication, UInt32(keyAELaunchedAsLogInItem))))
        XCTAssertFalse(LoginItem.opened(by: event(kAEOpenApplication, nil))); XCTAssertFalse(LoginItem.opened(by: nil))
        XCTAssertFalse(LoginItem.opened(by: event(kAEOpenApplication, UInt32(keyAELaunchedAsServiceItem))))
        XCTAssertFalse(LoginItem.opened(by: event(kAEReopenApplication, UInt32(keyAELaunchedAsLogInItem))))
    }
    func testWindowWaitsForTheLaunchReason() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: nil)
        let controller = try XCTUnwrap(storyboard.instantiateInitialController() as? MainWindowController)
        controller.showWindow(nil); XCTAssertEqual(controller.window?.isVisible, false)
        controller.finishLaunching(showingWindow: false); XCTAssertEqual(controller.window?.isVisible, false)
        controller.showWindow(nil); XCTAssertEqual(controller.window?.isVisible, true)
        controller.window?.orderOut(nil)
    }
    func testSettingsFitTheirPaneWithEveryMessageShown() throws {
        let (controller, _, message) = try open(FakeSystem()); let view = controller.view
        let stack = try XCTUnwrap(view.subviews.first as? NSStackView)
        for hidden in stack.arrangedSubviews.compactMap({ $0 as? NSTextField }) where hidden.isHidden || hidden === message { hidden.stringValue = NSLocalizedString("ChecksLoginApproval", comment: ""); hidden.isHidden = false }
        view.layoutSubtreeIfNeeded(); XCTAssertFalse(message.isHidden)
        XCTAssertGreaterThanOrEqual(stack.frame.minY, 16)
    }
}

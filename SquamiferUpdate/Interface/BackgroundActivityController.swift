// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import UserNotifications

@MainActor final class BackgroundActivityController: NSObject, NSMenuDelegate, UNUserNotificationCenterDelegate {
    static let preferencesChanged = Notification.Name("fr.squamifer.Update.backgroundPreferencesChanged")
    private lazy var timer = DueTimer { [weak self] in self?.checkIfDue() }
    private var statusItem: NSStatusItem?
    private var observers: [NSObjectProtocol] = []
    private var wakeObserver: NSObjectProtocol?
    private var inventory: [App] = []
    private var ledger = UpdateNotificationLedger(seen: UserDefaults.standard.dictionary(forKey: "NotifiedUpdates") as? [String: String] ?? [:])
    private var lastAttempt: Date?
    var showWindow: (() -> Void)?
    var showSettings: (() -> Void)?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        UpdateCheckCoordinator.shared.appProvider.addObserver(self) { [weak self] apps in
            self?.inventory = apps; self?.updateStatus(); self?.configureTimer(); self?.reportPublishers()
        }
        observers.append(NotificationCenter.default.addObserver(forName: Self.preferencesChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.configure() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UpdateCheckCoordinator.didFinish, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checked(); self?.configureTimer() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        })
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        configure()
    }
    private func configure() {
        let enabled = UserDefaults.standard.bool(forKey: "MenuBarMode")
        if enabled, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let menu = NSMenu(); menu.delegate = self; item.menu = menu
            item.button?.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Squamifer Update")
            item.button?.imagePosition = .imageLeading
            statusItem = item
        } else if !enabled, let item = statusItem { NSStatusBar.system.removeStatusItem(item); statusItem = nil }
        updateStatus()
        configureTimer()
    }
    private func configureTimer() {
        let defaults = UserDefaults.standard
        timer.schedule(BackgroundSchedule.nextDate(
            frequency: CheckFrequency(rawValue: defaults.integer(forKey: "CheckFrequency")) ?? .manual,
            lastCheck: defaults.object(forKey: "LastFullCheck") as? Date, lastAttempt: lastAttempt,
            snoozedUntil: inventory.compactMap(\.snoozedUntil)))
    }

    private func updateStatus() {
        let count = AppSummary(inventory).updates
        statusItem?.button?.title = count > 0 ? " \(count)" : ""
        statusItem?.button?.toolTip = String(format: NSLocalizedString("MenuUpdateCount", comment: "Available updates"), count)
    }
    private func checkIfDue() {
        timer.reset()
        defer { configureTimer() }
        UpdateCheckCoordinator.shared.refreshTimeSensitiveState()
        checked()
        let defaults = UserDefaults.standard
        let frequency = CheckFrequency(rawValue: defaults.integer(forKey: "CheckFrequency")) ?? .manual
        guard frequency.isDue(last: defaults.object(forKey: "LastFullCheck") as? Date),
              lastAttempt.map({ !(0..<BackgroundSchedule.retryInterval).contains(Date().timeIntervalSince($0)) }) ?? true else { return }
        lastAttempt = Date()
        UpdateCheckCoordinator.shared.run()
    }
    private func checked() {
        let apps = UpdateCheckCoordinator.shared.apps
        let previous = ledger.seen
        let new = ledger.newUpdates(in: apps)
        if previous != ledger.seen { UserDefaults.standard.set(ledger.seen, forKey: "NotifiedUpdates") }
        guard UserDefaults.standard.bool(forKey: "UpdateNotifications"), !new.isEmpty else { return }
        let content = Self.notification(for: new)
        // No sound, automatic installation or per-app notification flood.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "availableUpdates", content: content, trigger: nil))
    }
    /// Announces each new publisher of an application once, even across launches.
    private func reportPublishers() {
        let defaults = UserDefaults.standard, changed = inventory.filter { $0.publisherChange != nil && !$0.isIgnored }
        let known = defaults.dictionary(forKey: "NotifiedPublishers") as? [String: String] ?? [:]
        // The inventory is empty until the first scan ends: that says nothing about these applications.
        guard !inventory.isEmpty else { return }
        let seen = Dictionary(changed.map { ($0.identifier.path, $0.publisherChange?.current?.team ?? "") }) { $1 }
        let new = changed.filter { known[$0.identifier.path] != seen[$0.identifier.path] }
        guard !new.isEmpty else { return }
        defaults.set(known.merging(seen) { $1 }, forKey: "NotifiedPublishers")
        guard defaults.bool(forKey: "UpdateNotifications") else { return }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "publisherChanges", content: Self.publisherNotification(for: new), trigger: nil))
    }
    static func publisherNotification(for apps: [App]) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = NSLocalizedString("PublisherChangedTitle", comment: "Another publisher")
        content.body = String(format: NSLocalizedString("PublisherNotificationFormat", comment: "Apps to look at"), names(apps))
        content.threadIdentifier = "publisherChanges"
        return content
    }
    private static func names(_ apps: [App]) -> String { apps.prefix(3).map(\.name).joined(separator: ", ") + (apps.count > 3 ? "…" : "") }
    static func notification(for new: [App]) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(format: NSLocalizedString("MenuUpdateCount", comment: "Update count"), new.count)
        let critical = new.filter(\.isCriticalUpdate)
        if !critical.isEmpty { content.subtitle = String(format: NSLocalizedString("NotificationCriticalFormat", comment: "Critical updates"), names(critical)) }
        content.body = names(new)
        content.threadIdentifier = "availableUpdates"
        return content
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let count = AppSummary(inventory).updates
        let summary = NSMenuItem(title: String(format: NSLocalizedString("MenuUpdateCount", comment: "Update count"), count), action: nil, keyEquivalent: "")
        menu.addItem(summary); menu.addItem(.separator())
        for (title, action) in [("MenuOpenWindow", #selector(openWindow)), ("MenuCheckApps", #selector(checkNow)), ("MenuSettings", #selector(settings)), ("MenuQuit", #selector(quit))] {
            let item = NSMenuItem(title: NSLocalizedString(title, comment: "Menu bar action"), action: action, keyEquivalent: "")
            item.target = self; menu.addItem(item)
        }
    }
    @objc private func openWindow() { showWindow?() }
    @objc private func checkNow() { showWindow?(); UpdateCheckCoordinator.shared.run() }
    @objc private func settings() { showSettings?() }
    @objc private func quit() { NSApp.terminate(nil) }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in self.showWindow?(); completionHandler() }
    }
}

@MainActor final class CheckSettingsViewController: NSViewController {
    private let frequency = NSPopUpButton()
    private let notifications = NSButton(checkboxWithTitle: NSLocalizedString("ChecksNotify", comment: "Notify new updates"), target: nil, action: nil)
    private let menuBar = NSButton(checkboxWithTitle: NSLocalizedString("ChecksMenuBar", comment: "Menu bar mode"), target: nil, action: nil)
    private let permission = NSTextField(wrappingLabelWithString: "")
    private let openAtLogin = NSButton(checkboxWithTitle: NSLocalizedString("ChecksOpenAtLogin", comment: "Open the application at login"), target: nil, action: nil)
    /// Explains the setting, or what prevents it.
    private let loginMessage = NSTextField(wrappingLabelWithString: "")
    private static var loginHint: String { NSLocalizedString("ChecksLoginHint", comment: "The window stays closed at login") }
    private let loginItem: LoginItem
    private var activationObserver: NSObjectProtocol?

    init(loginItem: LoginItem? = nil) { self.loginItem = loginItem ?? .system; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { loginItem = .system; super.init(coder: coder) }
    isolated deinit { if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) } }
    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 370)) }
    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = NSTextField(labelWithString: NSLocalizedString("ChecksFrequency", comment: "Check frequency"))
        frequency.addItems(withTitles: CheckFrequency.allCases.map(\.title))
        frequency.selectItem(at: (CheckFrequency(rawValue: UserDefaults.standard.integer(forKey: "CheckFrequency")) ?? .manual).rawValue)
        frequency.target = self; frequency.action = #selector(changeFrequency)
        frequency.identifier = .init("settings.checkFrequency")
        frequency.setAccessibilityLabel(heading.stringValue)
        let row = NSStackView(views: [heading, frequency]); row.spacing = 16
        notifications.state = UserDefaults.standard.bool(forKey: "UpdateNotifications") ? .on : .off
        notifications.target = self; notifications.action = #selector(changeNotifications)
        menuBar.state = UserDefaults.standard.bool(forKey: "MenuBarMode") ? .on : .off
        menuBar.target = self; menuBar.action = #selector(changeMenuBar)
        openAtLogin.target = self; openAtLogin.action = #selector(changeOpenAtLogin)
        openAtLogin.identifier = .init("settings.openAtLogin"); loginMessage.identifier = .init("settings.openAtLoginMessage")
        // The same setting exists in System Settings; follow it when the user comes back.
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshOpenAtLogin() }
        }
        let hint = NSTextField(wrappingLabelWithString: NSLocalizedString("ChecksRunningHint", comment: "Only while running; no automatic installation"))
        let backgroundHint = NSTextField(wrappingLabelWithString: NSLocalizedString("ChecksMenuBarHint", comment: "Closing keeps the app running; Quit stops it"))
        for label in [hint, backgroundHint, permission, loginMessage] { label.font = .systemFont(ofSize: 12); label.textColor = .secondaryLabelColor }
        permission.isHidden = true; loginMessage.stringValue = Self.loginHint
        let separator = NSBox(); separator.boxType = .separator
        let stack = NSStackView(views: [row, hint, notifications, permission, separator, menuBar, backgroundHint, openAtLogin, loginMessage])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        for label in [hint, backgroundHint, permission, loginMessage] { label.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        separator.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 24), stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)])
    }
    override func viewWillAppear() { super.viewWillAppear(); refreshOpenAtLogin() }
    private func refreshOpenAtLogin() {
        openAtLogin.state = loginItem.isEnabled ? .on : .off
        if loginItem.isEnabled { loginMessage.stringValue = Self.loginHint }
    }
    @objc private func changeOpenAtLogin() {
        switch loginItem.setEnabled(openAtLogin.state == .on) {
        case .applied: loginMessage.stringValue = Self.loginHint
        case .needsApproval: loginMessage.stringValue = NSLocalizedString("ChecksLoginApproval", comment: "Allow opening at login in System Settings")
        case .failed(let reason): loginMessage.stringValue = reason
        }
        openAtLogin.state = loginItem.isEnabled ? .on : .off
    }
    private func changed() { NotificationCenter.default.post(name: BackgroundActivityController.preferencesChanged, object: nil) }
    @objc private func changeFrequency() { UserDefaults.standard.set(frequency.indexOfSelectedItem, forKey: "CheckFrequency"); changed() }
    @objc private func changeMenuBar() { UserDefaults.standard.set(menuBar.state == .on, forKey: "MenuBarMode"); changed() }
    @objc private func changeNotifications() {
        guard notifications.state == .on else { UserDefaults.standard.set(false, forKey: "UpdateNotifications"); changed(); return }
        notifications.isEnabled = false
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.notifications.isEnabled = true; self.notifications.state = granted ? .on : .off
                UserDefaults.standard.set(granted, forKey: "UpdateNotifications")
                self.permission.stringValue = NSLocalizedString("ChecksPermissionDenied", comment: "Enable notifications in System Settings")
                self.permission.isHidden = granted; self.changed()
            }
        }
    }
}

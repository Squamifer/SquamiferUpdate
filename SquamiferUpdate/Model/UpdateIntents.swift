// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppIntents
import AppKit

// Actions offered to Shortcuts, Spotlight and Siri. None of them installs anything.

/// Checks every application without opening the window.
struct CheckForUpdatesIntent: AppIntent {
    static let title = LocalizedStringResource("IntentCheckTitle", defaultValue: "Check for Updates")
    static let description = IntentDescription(LocalizedStringResource("IntentCheckDescription", defaultValue: "Checks your applications in the background and returns the names of those with an available update. Nothing is installed."))
    static let supportedModes: IntentModes = .background

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        AppDelegate.isServingBackgroundIntent = true
        let complete = await UpdateCheckCoordinator.shared.checkAll()
        let summary = IntentSummary(UpdateCheckCoordinator.shared.apps, complete: complete)
        return .result(value: summary.names, dialog: IntentDialog(stringLiteral: summary.text))
    }
}

struct ShowUpdatesIntent: AppIntent {
    static let title = LocalizedStringResource("IntentShowTitle", defaultValue: "Show Updates")
    static let description = IntentDescription(LocalizedStringResource("IntentShowDescription", defaultValue: "Opens the list of available updates."))
    static let supportedModes: IntentModes = .foreground(.immediate)

    @MainActor func perform() async throws -> some IntentResult {
        (NSApp.delegate as? AppDelegate)?.showMainWindow()
        return .result()
    }
}

struct UpdateShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .teal
    // Phrases are translated in AppShortcuts.strings.
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CheckForUpdatesIntent(), phrases: ["Check for updates with \(.applicationName)", "Check my applications with \(.applicationName)"],
                    shortTitle: LocalizedStringResource("IntentCheckTitle", defaultValue: "Check for Updates"), systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(intent: ShowUpdatesIntent(), phrases: ["Show updates in \(.applicationName)"],
                    shortTitle: LocalizedStringResource("IntentShowTitle", defaultValue: "Show Updates"), systemImageName: "list.bullet")
    }
}

/// What a check says once it is over, in one sentence.
struct IntentSummary {
    let names: [String]
    let text: String
    init(_ apps: [App], complete: Bool) {
        let available = apps.filter { $0.updateAvailable && !$0.isIgnored && !$0.isSnoozed && !$0.isCachedResult }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        names = available.map(\.name)
        let result = names.isEmpty ? NSLocalizedString("IntentNoUpdate", comment: "Nothing to update")
            : String(format: NSLocalizedString("MenuUpdateCount", comment: "Update count"), names.count) + NSLocalizedString("IntentListSeparator", comment: "Between a count and names") + names.joined(separator: ", ")
        // “No update” would be wrong while some applications have no answer yet.
        text = complete ? result : [names.isEmpty ? nil : result, NSLocalizedString("IntentIncomplete", comment: "Check not finished")].compactMap { $0 }.joined(separator: ". ")
    }
}

extension UpdateCheckCoordinator {
    /// Results this recent answer a new request as well.
    private static let freshness: TimeInterval = 60

    /// Checks all applications and waits for their results. Returns `false` if some are still missing at the end.
    @MainActor func checkAll(timeout: TimeInterval = 25) async -> Bool {
        let start = Date()
        func isComplete() -> Bool { Self.isComplete(apps, since: start.addingTimeInterval(-Self.freshness)) }
        if isComplete() { return true }
        run()
        while !isComplete() {
            guard Date().timeIntervalSince(start) < timeout, (try? await Task.sleep(for: .milliseconds(100))) != nil else { return false }
        }
        return true
    }
    static func isComplete(_ apps: [App], since date: Date) -> Bool {
        !apps.isEmpty && apps.allSatisfy { !$0.isCachedResult && ($0.checkedAt ?? .distantPast) >= date }
    }
}

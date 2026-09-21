// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// The label and its action stay paired; an external update must never open the installed app by accident.
struct UpdateActionPresentation: Equatable {
    enum Action { case update, open, refresh }
    let title: String
    let subtitle: String?
    let action: Action

    init(app: App) {
        let canRequestUpdate = app.updateAvailable && (app.usesBuiltInUpdater || app.externalUpdaterName != nil)
        if app.isCachedResult || app.hasCheckError {
            title = NSLocalizedString("CheckAgainAction", comment: "Verify before acting")
            subtitle = nil; action = .refresh
        } else if canRequestUpdate {
            title = NSLocalizedString("UpdateAction", comment: "Update")
            action = .update
            let destination = app.source == .appStore ? NSLocalizedString("AppStoreSource", comment: "Mac App Store") : app.externalUpdaterName
            subtitle = destination.map { String(format: NSLocalizedString("ExternalUpdateActionWithAppName", comment: "in external updater"), $0) }
        } else {
            title = NSLocalizedString("OpenAction", comment: "Open installed app")
            subtitle = nil
            action = .open
        }
    }
}

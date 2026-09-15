//
//  MainWindowController+Toolbar.swift
//  Latest
//
//  Created by Max Langer on 11.10.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-15. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

extension MainWindowController: NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.checkForUpdatesActionItem, .sidebarTrackingSeparator, .flexibleSpace, .updateAllActionItem, .historyActionItem, .moreActionItem]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if identifier == .sidebarTrackingSeparator, let split = mainSplitViewController {
            return NSTrackingSeparatorToolbarItem(identifier: identifier, splitView: split.splitView, dividerIndex: 0)
        }
        if identifier == .moreActionItem {
            let item = NSMenuToolbarItem(itemIdentifier: identifier)
            item.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: NSLocalizedString("Design_More", comment: "More actions"))
            item.label = NSLocalizedString("Design_More", comment: "More actions")
            item.isBordered = true; item.showsIndicator = false
            let menu = NSMenu()
            for (title, action) in [("UpdateSelectedAction", #selector(updateSelected(_:))), ("Nav_ignored", #selector(toggleShowIgnoredUpdates(_:))), ("DiagnosticAction", #selector(exportDiagnostics(_:))), ("Nav_settings", #selector(showSettings(_:)))] {
                let menuItem = NSMenuItem(title: NSLocalizedString(title, comment: "Window actions"), action: action, keyEquivalent: "")
                menuItem.target = self; menu.addItem(menuItem)
            }
            item.menu = menu
            return item
        }
        let item = ValidatedToolbarItem(itemIdentifier: identifier)
        item.target = self; item.isBordered = true
        switch identifier {
        case .checkForUpdatesActionItem:
            item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
            item.label = NSLocalizedString("RefreshAction", comment: "Refresh")
            item.toolTip = NSLocalizedString("CheckForUpdatesToolbarItemToolTip", comment: "Check apps")
            item.action = #selector(reload(_:))
        case .updateAllActionItem:
            let button = NSButton(title: NSLocalizedString("UpdateAllAction", comment: "Update all eligible apps"), target: self, action: #selector(updateAll(_:)))
            button.bezelStyle = .glass; button.controlSize = .regular
            button.font = .systemFont(ofSize: 12, weight: .medium)
            item.view = button
            item.label = button.title
            item.action = #selector(updateAll(_:))
            item.toolTip = NSLocalizedString("UpdateAllToolbarItemToolTip", comment: "Bulk excludes external actions")
        case .historyActionItem:
            item.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
            item.label = WorkspaceRoute.history.title
            item.toolTip = item.label; item.action = #selector(showHistory(_:))
        default: return nil
        }
        return item
    }
}
private extension NSToolbarItem.Identifier {
    static let checkForUpdatesActionItem = Self("fr.squamifer.Update.refresh")
    static let updateAllActionItem = Self("fr.squamifer.Update.updateAll")
    static let historyActionItem = Self("fr.squamifer.Update.history")
    static let moreActionItem = Self("fr.squamifer.Update.more")
}

/// AppKit skips target validation for custom-view items; keep the glass button's state in sync.
final class ValidatedToolbarItem: NSToolbarItem {
    override func validate() {
        guard let control = view as? NSControl, let validator = target as? NSToolbarItemValidation else { super.validate(); return }
        isEnabled = validator.validateToolbarItem(self)
        control.isEnabled = isEnabled
    }
}

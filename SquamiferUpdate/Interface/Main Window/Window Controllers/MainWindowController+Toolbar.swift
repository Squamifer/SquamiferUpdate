//
//  MainWindowController+Toolbar.swift
//  Latest
//
//  Created by Max Langer on 11.10.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

import AppKit

extension MainWindowController: NSToolbarDelegate {
	
	// MARK: - Toolbar Delegate
	
	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		let items: [NSToolbarItem.Identifier] = [
			.flexibleSpace,
			.progressIndicatorItem,
			.checkForUpdatesActionItem,
			 .updateSelectedActionItem,
            .updateAllActionItem
		]
		
		// Items sit in sidebar

		
		return items
	}
	
	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		toolbarDefaultItemIdentifiers(toolbar)
	}
	
	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.target = self
		
		switch itemIdentifier {
		case .progressIndicatorItem:
			item.view = progressIndicator
		case .checkForUpdatesActionItem:
			item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
			item.toolTip = NSLocalizedString("CheckForUpdatesToolbarItemToolTip", comment: "Tool tip of a toolbar button that checks for updates")
			item.action = #selector(reload(_:))
            item.label = NSLocalizedString("RefreshAction", comment: "Refresh inventory")
        case .updateSelectedActionItem:
            item.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: nil)
            item.label = NSLocalizedString("UpdateSelectedAction", comment: "Update selected installable applications")
            item.action = #selector(updateSelected(_:))
		case .updateAllActionItem:
			item.image = NSImage(systemSymbolName: "square.stack.3d.up.badge.automatic", accessibilityDescription: nil)
            item.label = NSLocalizedString("UpdateAllAction", comment: "Update all installable applications")
			item.toolTip = NSLocalizedString("UpdateAllToolbarItemToolTip", comment: "Tool tip of a toolbar button that performs updates for all apps with update available")
			item.action = #selector(updateAll(_:))
		default:
			return nil
		}
		
		return item
	}
	
}

private extension NSToolbarItem.Identifier {
    static let updateSelectedActionItem = NSToolbarItem.Identifier("fr.squamifer.Update.updateSelected")
	/// The item showing the progress indicator.
	static let progressIndicatorItem = NSToolbarItem.Identifier("fr.squamifer.Update.reloadProgressIndicatorItem")

	/// Action for checking for updates
	static let checkForUpdatesActionItem = NSToolbarItem.Identifier("fr.squamifer.Update.checkForUpdatesActionItem")
	
	/// Action for updating all apps.
	static let updateAllActionItem = NSToolbarItem.Identifier("fr.squamifer.Update.updateAllActionItem")
}

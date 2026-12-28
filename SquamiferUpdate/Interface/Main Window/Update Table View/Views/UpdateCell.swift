//
//  UpdateCell.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

/// Standard source-list cell: app icon, name, version and a discreet status symbol.
final class UpdateCell: NSTableCellView {
    private let name = NSTextField(labelWithString: "")
    private let version = NSTextField(labelWithString: "")
    private let status = NSImageView()
    private let spinner = NSProgressIndicator()
    var app: App? {
        willSet { if let app { UpdateQueue.shared.removeObserver(self, for: app.identifier) } }
        didSet {
            guard let app else { return }
            name.attributedStringValue = app.highlightedName(for: filterQuery)
            version.stringValue = HistoryEntry.version(app.version)
            if app.updateAvailable { version.stringValue += " → " + HistoryEntry.version(app.remoteVersion) }
            version.toolTip = version.stringValue
            setAccessibilityLabel([app.name, version.stringValue, app.source.sourceName ?? ""].joined(separator: ", "))
            render(UpdateQueue.shared.state(for: app.identifier))
            UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] state in
                guard self?.app?.identifier == app.identifier else { return }
                self?.render(state)
            }
        }
    }
    var filterQuery: String? { didSet { name.attributedStringValue = app?.highlightedName(for: filterQuery) ?? NSAttributedString() } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        let icon = NSImageView(); imageView = icon
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 40).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 40).isActive = true
        name.font = .systemFont(ofSize: 13, weight: .medium); name.lineBreakMode = .byTruncatingTail
        version.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular); version.textColor = .secondaryLabelColor; version.lineBreakMode = .byTruncatingTail
        let labels = NSStackView(views: [name, version]); labels.orientation = .vertical; labels.alignment = .leading; labels.spacing = 5
        labels.setContentHuggingPriority(.defaultLow, for: .horizontal)
        status.symbolConfiguration = .init(pointSize: 12, weight: .medium)
        status.widthAnchor.constraint(equalToConstant: 16).isActive = true
        spinner.style = .spinning; spinner.controlSize = .small
        let line = NSStackView(views: [icon, labels, NSView(), status, spinner]); line.distribution = .fill; line.orientation = .horizontal; line.alignment = .centerY; line.spacing = 10
        line.translatesAutoresizingMaskIntoConstraints = false; addSubview(line)
        NSLayoutConstraint.activate([line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10), line.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    deinit { if let app { UpdateQueue.shared.removeObserver(self, for: app.identifier) } }
    private func render(_ state: UpdateOperation.ProgressState) {
        guard let app else { return }
        spinner.stopAnimation(nil); spinner.isHidden = true; status.isHidden = false
        let symbol: String
        switch state {
        case .error(let error): symbol = "exclamationmark.circle"; status.toolTip = error.localizedDescription; status.contentTintColor = .systemOrange
        case .none:
            if app.isSnoozed { symbol = "clock"; status.contentTintColor = .secondaryLabelColor }
            else if app.publisherChange != nil { symbol = "person.crop.circle.badge.exclamationmark"; status.contentTintColor = .systemOrange }
            else if app.isCachedResult { symbol = "clock.arrow.circlepath"; status.contentTintColor = .secondaryLabelColor }
            else if app.hasCheckError { symbol = "exclamationmark.circle"; status.contentTintColor = .systemOrange }
            else if app.isCriticalUpdate { symbol = "exclamationmark.shield"; status.contentTintColor = .systemRed }
            else if app.updateAvailable { symbol = "arrow.down.circle"; status.contentTintColor = .secondaryLabelColor }
            else if app.hasUpdateInformation { symbol = "checkmark"; status.contentTintColor = .tertiaryLabelColor }
            else { symbol = "minus"; status.contentTintColor = .tertiaryLabelColor }
            status.toolTip = app.isSnoozed ? NSLocalizedString("SnoozedSection", comment: "Snoozed") : app.publisherChange != nil ? NSLocalizedString("PublisherChangedTitle", comment: "Another publisher") : (app.isCachedResult ? NSLocalizedString("CachedResultLabel", comment: "Saved result") : (app.hasCheckError ? app.error?.localizedDescription : (app.isCriticalUpdate ? NSLocalizedString("CriticalUpdateStatus", comment: "Critical update") : app.capability.label)))
        default: status.isHidden = true; spinner.isHidden = false; spinner.startAnimation(nil); return
        }
        // System symbol images may be shared; the description belongs to this individual view.
        status.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        status.setAccessibilityLabel(status.toolTip)
    }
}

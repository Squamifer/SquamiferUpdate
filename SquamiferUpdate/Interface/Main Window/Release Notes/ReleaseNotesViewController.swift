//
//  UpdateDetailsViewController.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

/// A quiet, native detail pane. The only prominent action names what will actually happen.
final class ReleaseNotesViewController: NSViewController {
    private let icon = NSImageView()
    private let name = NSTextField(wrappingLabelWithString: "")
    private let source = NSTextField(labelWithString: "")
    private let versions = NSTextField(wrappingLabelWithString: "")
    private let freshness = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let snoozeButton = NSButton()
    private let recheckButton = NSButton()
    private let steps = NSTextField(wrappingLabelWithString: "")
    private let actionButton = NSButton()
    private let destination = NSTextField(labelWithString: "")
    private let storeAlternativeButton = NSButton()
    private let storeAlternativeExplanation = NSTextField(wrappingLabelWithString: "")
    private let storeAlternativeGroup = NSStackView()
    private let explanation = NSTextField(wrappingLabelWithString: "")
    private let publisherExplanation = NSTextField(wrappingLabelWithString: "")
    private let publisherGroup = NSStackView()
    private let progress = NSProgressIndicator()
    private let progressLabel = NSTextField(wrappingLabelWithString: "")
    private let notesTitle = NSTextField(labelWithString: NSLocalizedString("Design_WhatsNew", comment: "Release notes heading"))
    private let date = NSTextField(labelWithString: "")
    private let notes = NSTextView()
    private let scroll = NSScrollView()
    private let document = DetailDocumentView()
    private var notesHeight: NSLayoutConstraint!
    private let body = NSStackView()
    private let empty = NSStackView()
    private let releaseNotesProvider: ReleaseNotesProvider
    private var requestID = UUID()
    /// What the notes area currently shows or is loading. Every check creates new `App` values, most often with the same notes.
    private struct NotesContent: Equatable {
        let app: App.Bundle.Identifier
        let version: [String?]
        let notes: App.Update.ReleaseNotes?
        let error: String?
        init(_ app: App) {
            self.app = app.identifier
            version = [app.version.versionNumber, app.version.buildNumber, app.remoteVersion?.versionNumber, app.remoteVersion?.buildNumber]
            notes = app.releaseNotes
            error = app.error?.localizedDescription
        }
    }
    private var notesContent: NotesContent?
    private var notesRequestID = UUID()
    private var loadingTask: DispatchWorkItem?
    private var state = UpdateOperation.ProgressState.none
    private(set) var app: App?
    private var actionPresentation: UpdateActionPresentation?
    private let storeResolver: AppStoreAlternativeResolver
    private var storeLookupTask: Task<Void, Never>?
    private var storeAlternative: AppStoreEntry?

    init(storeResolver: AppStoreAlternativeResolver = .shared, releaseNotesProvider: ReleaseNotesProvider = ReleaseNotesProvider()) {
        self.storeResolver = storeResolver
        self.releaseNotesProvider = releaseNotesProvider
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        storeResolver = .shared
        releaseNotesProvider = ReleaseNotesProvider()
        super.init(coder: coder)
    }

    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 660)) }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildInterface()
        display(releaseNotesFor: nil)
    }
    deinit {
        loadingTask?.cancel()
        storeLookupTask?.cancel()
        if let app { UpdateQueue.shared.removeObserver(self, for: app.identifier) }
    }

    private func buildInterface() {
        name.font = .systemFont(ofSize: 27, weight: .semibold)
        name.maximumNumberOfLines = 2
        source.font = .systemFont(ofSize: 12); source.textColor = .secondaryLabelColor
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        icon.widthAnchor.constraint(equalToConstant: 72).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 72).isActive = true
        let identity = NSStackView(views: [name, source]); identity.orientation = .vertical; identity.alignment = .leading; identity.spacing = 5
        let header = NSStackView(views: [icon, identity]); header.orientation = .horizontal; header.alignment = .centerY; header.spacing = 16
        identity.setContentHuggingPriority(.defaultLow, for: .horizontal)
        versions.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
        versions.textColor = .secondaryLabelColor; versions.isSelectable = true
        versions.maximumNumberOfLines = 2
        freshness.font = .systemFont(ofSize: 11); freshness.textColor = .secondaryLabelColor
        freshness.identifier = .init("detail.freshness")
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.identifier = .init("detail.status")
        steps.font = .systemFont(ofSize: 11, weight: .medium); steps.textColor = .secondaryLabelColor
        steps.identifier = .init("detail.steps")
        snoozeButton.bezelStyle = .rounded; snoozeButton.controlSize = .small
        snoozeButton.target = self; snoozeButton.action = #selector(snooze(_:))
        snoozeButton.identifier = .init("detail.snooze")
        recheckButton.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        recheckButton.bezelStyle = .accessoryBarAction; recheckButton.isBordered = false
        recheckButton.toolTip = NSLocalizedString("CheckAgainAction", comment: "Recheck")
        recheckButton.setAccessibilityLabel(recheckButton.toolTip)
        recheckButton.target = self; recheckButton.action = #selector(recheck(_:))

        actionButton.bezelStyle = .glass
        actionButton.controlSize = .large
        actionButton.font = .systemFont(ofSize: 14, weight: .semibold)
        actionButton.target = self; actionButton.action = #selector(performPrimaryAction(_:))
        actionButton.identifier = .init("detail.primaryAction")
        actionButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        destination.font = .systemFont(ofSize: 11); destination.textColor = .secondaryLabelColor
        destination.identifier = .init("detail.actionDestination")
        let primary = NSStackView(views: [actionButton, destination]); primary.orientation = .vertical; primary.alignment = .centerX; primary.spacing = 5
        let actionGroup = NSStackView(views: [primary, snoozeButton, NSView(), recheckButton]); actionGroup.orientation = .horizontal; actionGroup.alignment = .top; actionGroup.spacing = 12; actionGroup.distribution = .fill
        primary.setContentHuggingPriority(.required, for: .horizontal)
        snoozeButton.setContentHuggingPriority(.required, for: .horizontal)
        storeAlternativeButton.title = NSLocalizedString("StoreAlternativeAction", comment: "Show verified store edition")
        storeAlternativeButton.bezelStyle = .glass
        storeAlternativeButton.target = self; storeAlternativeButton.action = #selector(openStoreAlternative(_:))
        storeAlternativeButton.identifier = .init("detail.storeAlternative")
        storeAlternativeExplanation.stringValue = NSLocalizedString("StoreAlternativeExplanation", comment: "Store edition may require a separate purchase")
        storeAlternativeExplanation.font = .systemFont(ofSize: 11); storeAlternativeExplanation.textColor = .secondaryLabelColor
        storeAlternativeGroup.orientation = .vertical; storeAlternativeGroup.alignment = .leading; storeAlternativeGroup.spacing = 6
        storeAlternativeGroup.addArrangedSubview(storeAlternativeButton); storeAlternativeGroup.addArrangedSubview(storeAlternativeExplanation)
        storeAlternativeExplanation.widthAnchor.constraint(equalTo: storeAlternativeGroup.widthAnchor).isActive = true
        storeAlternativeGroup.isHidden = true
        let publisherTitle = NSTextField(labelWithString: NSLocalizedString("PublisherChangedTitle", comment: "Another publisher"))
        publisherTitle.font = .systemFont(ofSize: 13, weight: .medium); publisherTitle.textColor = .systemOrange
        publisherExplanation.font = .systemFont(ofSize: 12); publisherExplanation.textColor = .secondaryLabelColor; publisherExplanation.isSelectable = true
        publisherExplanation.identifier = .init("detail.publisher")
        let acknowledge = NSButton(title: NSLocalizedString("PublisherAcknowledge", comment: "Accept the new publisher"), target: self, action: #selector(acknowledgePublisher(_:)))
        acknowledge.bezelStyle = .rounded; acknowledge.controlSize = .small; acknowledge.identifier = .init("detail.acknowledgePublisher")
        publisherGroup.orientation = .vertical; publisherGroup.alignment = .leading; publisherGroup.spacing = 6
        [publisherTitle, publisherExplanation, acknowledge].forEach { publisherGroup.addArrangedSubview($0) }
        publisherExplanation.widthAnchor.constraint(equalTo: publisherGroup.widthAnchor).isActive = true
        publisherGroup.isHidden = true
        explanation.font = .systemFont(ofSize: 12); explanation.textColor = .secondaryLabelColor
        explanation.maximumNumberOfLines = 3
        progress.identifier = .init("detail.progress")
        progressLabel.identifier = .init("detail.progressLabel")
        progress.style = .bar; progress.minValue = 0; progress.maxValue = 1
        progressLabel.font = .systemFont(ofSize: 12); progressLabel.textColor = .secondaryLabelColor; progressLabel.isSelectable = true
        progressLabel.maximumNumberOfLines = 3
        notesTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        date.font = .systemFont(ofSize: 11); date.textColor = .secondaryLabelColor
        let notesHeader = NSStackView(views: [notesTitle, NSView(), date]); notesHeader.orientation = .horizontal; notesHeader.alignment = .firstBaseline
        let separator = NSBox(); separator.boxType = .separator

        body.orientation = .vertical; body.alignment = .leading; body.spacing = 12
        for child in [header, versions, statusLabel, freshness, publisherGroup, actionGroup, explanation, storeAlternativeGroup, steps, progress, progressLabel, separator, notesHeader] {
            body.addArrangedSubview(child)
            child.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true
        }
        body.setCustomSpacing(4, after: versions)
        body.setCustomSpacing(4, after: statusLabel)
        body.setCustomSpacing(16, after: freshness)
        body.setCustomSpacing(16, after: publisherGroup)
        body.setCustomSpacing(14, after: progressLabel)
        body.setCustomSpacing(20, after: separator)

        notes.isEditable = false; notes.isSelectable = true; notes.isRichText = false
        notes.drawsBackground = false; notes.font = .systemFont(ofSize: 14); notes.textColor = .labelColor
        notes.isVerticallyResizable = false; notes.isHorizontallyResizable = false
        notes.autoresizingMask = []; notes.textContainer?.widthTracksTextView = true
        notes.textContainer?.lineFragmentPadding = 0
        notes.textContainerInset = NSSize(width: 0, height: 8)
        notes.minSize = .zero; notes.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        notes.setAccessibilityLabel(NSLocalizedString("Design_WhatsNew", comment: "Release notes"))
        scroll.documentView = document; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.drawsBackground = false; scroll.borderType = .noBorder
        scroll.isTouchScrollingEnabled = true

        let emptyIcon = NSImageView(image: NSImage(systemSymbolName: "square.stack.3d.up", accessibilityDescription: nil)!)
        emptyIcon.symbolConfiguration = .init(pointSize: 38, weight: .ultraLight)
        emptyIcon.contentTintColor = .tertiaryLabelColor
        let emptyTitle = NSTextField(labelWithString: NSLocalizedString("Design_SelectApp", comment: "Empty detail title"))
        emptyTitle.font = .systemFont(ofSize: 20, weight: .medium)
        let emptyDescription = NSTextField(wrappingLabelWithString: NSLocalizedString("Design_SelectAppDescription", comment: "Empty detail explanation"))
        emptyDescription.font = .systemFont(ofSize: 13); emptyDescription.textColor = .secondaryLabelColor; emptyDescription.alignment = .center
        empty.orientation = .vertical; empty.alignment = .centerX; empty.spacing = 12
        [emptyIcon, emptyTitle, emptyDescription].forEach { empty.addArrangedSubview($0) }

        for child in [scroll, empty] { child.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(child) }
        for child in [body, notes] { child.translatesAutoresizingMaskIntoConstraints = false; document.addSubview(child) }
        document.translatesAutoresizingMaskIntoConstraints = false
        notesHeight = notes.heightAnchor.constraint(equalToConstant: 100)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            body.topAnchor.constraint(equalTo: document.topAnchor, constant: 28), body.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 30), body.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -30),
            notes.topAnchor.constraint(equalTo: body.bottomAnchor, constant: 8), notes.leadingAnchor.constraint(equalTo: body.leadingAnchor), notes.trailingAnchor.constraint(equalTo: body.trailingAnchor), notes.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24), notesHeight,
            empty.centerXAnchor.constraint(equalTo: view.centerXAnchor), empty.centerYAnchor.constraint(equalTo: view.centerYAnchor), empty.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -60)
        ])
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        resizeNotes()
    }
    private func resizeNotes() {
        guard let container = notes.textContainer, let manager = notes.layoutManager, notes.bounds.width > 0 else { return }
        container.containerSize = NSSize(width: notes.bounds.width, height: .greatestFiniteMagnitude)
        manager.ensureLayout(for: container)
        let height = max(100, ceil(manager.usedRect(for: container).height) + 16)
        if abs(notesHeight.constant - height) > 0.5 { notesHeight.constant = height }
    }

    func display(releaseNotesFor newApp: App?) {
        guard isViewLoaded else { _ = view; display(releaseNotesFor: newApp); return }
        if let app { UpdateQueue.shared.removeObserver(self, for: app.identifier) }
        requestID = UUID(); let request = requestID
        let isSameApp = newApp != nil && newApp?.identifier == app?.identifier && newApp?.bundleIdentifier == app?.bundleIdentifier
        storeLookupTask?.cancel(); storeLookupTask = nil
        // The resolver answers again from its cache; hiding the group in between would only make it blink.
        if !isSameApp || newApp.map({ $0.isCachedResult || !AppStoreAlternativeResolver.isEligible($0) }) ?? true {
            storeAlternative = nil; storeAlternativeGroup.isHidden = true
        }
        app = newApp
        body.isHidden = newApp == nil; scroll.isHidden = newApp == nil; empty.isHidden = newApp != nil
        guard let app = newApp else { loadingTask?.cancel(); notesContent = nil; return }
        actionPresentation = UpdateActionPresentation(app: app)
        name.stringValue = app.name
        source.stringValue = app.source == .homebrew && !app.usesBuiltInUpdater ? NSLocalizedString("Design_HomebrewCatalog", comment: "Version catalog only") : (app.source.sourceName ?? NSLocalizedString("UnknownSource", comment: "Unknown source"))
        source.toolTip = app.fileURL.path
        versions.stringValue = app.localizedVersionInformation?.combined(includeNew: app.updateAvailable) ?? HistoryEntry.version(app.version)
        versions.toolTip = versions.stringValue
        if !isSameApp { icon.image = nil }
        IconCache.shared.icon(for: app) { [weak self] image in
            guard let self, self.requestID == request else { return }; self.icon.image = image
        }
        date.stringValue = app.latestUpdateDate?.formatted(date: .abbreviated, time: .omitted) ?? ""
        let checked = app.checkedAt.map { String(format: NSLocalizedString(app.hasCheckError ? "CheckAttemptedAtFormat" : "CheckedAtFormat", comment: "Last check"), $0.formatted(date: .abbreviated, time: .shortened)) }
        freshness.stringValue = [app.isCachedResult ? NSLocalizedString("CachedResultLabel", comment: "Saved result") : nil, checked].compactMap { $0 }.joined(separator: " · ")
        freshness.isHidden = freshness.stringValue.isEmpty
        updateStatusLabel()
        publisherGroup.isHidden = app.publisherChange == nil
        publisherExplanation.stringValue = app.publisherChange?.explanation ?? ""
        snoozeButton.title = NSLocalizedString(app.isSnoozed ? "UnsnoozeAction" : "SnoozeAction", comment: "Snooze update")
        if app.isCachedResult { explanation.stringValue = NSLocalizedString("CachedResultExplanation", comment: "Verify saved version before installation") }
        else if app.hasCheckError { explanation.stringValue = app.error?.localizedDescription ?? "" }
        else if app.updateAvailable && app.source == .appStore { explanation.stringValue = NSLocalizedString("Design_AppStoreExplanation", comment: "Manual App Store update") }
        else if app.updateAvailable && app.capability == .checkOnly { explanation.stringValue = NSLocalizedString("Design_CheckOnlyExplanation", comment: "No integrated installer") }
        else if !app.hasUpdateInformation { explanation.stringValue = NSLocalizedString("Design_UnverifiedExplanation", comment: "Unknown update status") }
        else { explanation.stringValue = "" }
        explanation.isHidden = explanation.stringValue.isEmpty
        if !app.isCachedResult && AppStoreAlternativeResolver.isEligible(app) {
            let bundleIdentifier = app.bundleIdentifier
            let resolver = storeResolver
            storeLookupTask = Task { [weak self] in
                let entry = await resolver.resolve(bundleIdentifier: bundleIdentifier)
                guard !Task.isCancelled else { return }
                await MainActor.run { [weak self] in
                    guard let self, self.requestID == request else { return }
                    self.storeAlternative = entry
                    self.storeAlternativeGroup.isHidden = entry == nil
                }
            }
        }
        loadNotes(for: app)
        render(UpdateQueue.shared.state(for: app.identifier))
        UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] state in
            guard self?.requestID == request else { return }
            self?.render(state)
        }
    }

    /// Keeps the text and the reading position when a check returns the notes already on screen.
    private func loadNotes(for app: App) {
        let content = NotesContent(app)
        guard content != notesContent else { return }
        notesContent = content
        notesRequestID = UUID(); let request = notesRequestID
        loadingTask?.cancel()
        notes.string = ""
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.notesRequestID == request else { return }
            self.setNotes(NSLocalizedString("Design_LoadingNotes", comment: "Loading release notes"), secondary: true)
        }
        loadingTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180), execute: task)
        releaseNotesProvider.releaseNotes(for: app) { [weak self] result in
            guard let self, self.notesRequestID == request, self.notesContent == content else { return }
            self.loadingTask?.cancel()
            switch result {
            case .success(let text): self.setNotes(text.string, secondary: false)
            case .failure(let error):
                // A download can succeed next time; the other failures depend only on the content itself.
                if case .url = content.notes { self.notesContent = nil }
                if case UpdateError.releaseNotesUnavailable = error {
                    self.setNotes(NSLocalizedString("Design_NoNotes", comment: "No release notes"), secondary: true)
                } else {
                    self.setNotes(String(format: NSLocalizedString("Design_NotesError", comment: "Release notes loading error"), error.localizedDescription), secondary: true)
                }
            }
        }
    }

    private func setNotes(_ text: String, secondary: Bool) {
        let paragraph = NSMutableParagraphStyle(); paragraph.lineSpacing = 5; paragraph.paragraphSpacing = 10
        notes.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: secondary ? NSColor.secondaryLabelColor : NSColor.labelColor, .paragraphStyle: paragraph]))
        resizeNotes()
        scroll.contentView.scroll(to: .zero)
    }

    private func updateStatusLabel() {
        guard let app else { return }
        statusLabel.stringValue = NSLocalizedString(app.isCachedResult ? "CachedStatus" : (app.hasCheckError ? "CheckFailedStatus" : (app.isCriticalUpdate ? "CriticalUpdateStatus" : app.updateAvailable ? "AvailableStatus" : (app.hasUpdateInformation ? "CurrentStatus" : "UnverifiedStatus"))), comment: "Update status")
        statusLabel.textColor = app.hasCheckError ? .systemOrange : (app.isCriticalUpdate && !app.isCachedResult && !app.isSnoozed ? .systemRed : .labelColor)
        if app.isSnoozed, let until = app.snoozedUntil { statusLabel.stringValue = String(format: NSLocalizedString("SnoozedUntilFormat", comment: "Snooze expiry"), until.formatted(date: .abbreviated, time: .shortened)) }
    }
    func render(_ state: UpdateOperation.ProgressState) {
        self.state = state
        updateStatusLabel()
        actionButton.isEnabled = true; progress.isHidden = true; progressLabel.isHidden = true; steps.isHidden = true
        snoozeButton.isHidden = app?.updateAvailable != true || app?.isUpdating == true
        recheckButton.isHidden = app?.isUpdating == true || app?.source == App.Source.none
        destination.stringValue = actionPresentation?.subtitle ?? ""
        destination.isHidden = destination.stringValue.isEmpty
        actionButton.title = actionPresentation?.title ?? ""
        progress.stopAnimation(nil)
        switch state {
        case .none: break
        case .error(let error):
            statusLabel.stringValue = NSLocalizedString("InstallationFailedStatus", comment: "Installation failed")
            statusLabel.textColor = .systemOrange
            actionButton.title = NSLocalizedString(app?.isCachedResult == false && (app?.usesBuiltInUpdater == true || app?.externalUpdaterName != nil) ? "RetryAction" : "CheckAgainAction", comment: "Retry or recheck")
            progressLabel.stringValue = error.localizedDescription; progressLabel.textColor = .systemOrange; progressLabel.isHidden = false
        default:
            statusLabel.stringValue = NSLocalizedString("InstallationActiveStatus", comment: "Update in progress")
            statusLabel.textColor = .labelColor
            destination.isHidden = true; progress.isHidden = false; progressLabel.isHidden = false
            snoozeButton.isHidden = true; recheckButton.isHidden = true; steps.isHidden = false
            let stage: Int
            switch state { case .installing, .extracting: stage = 2; case .validating: stage = 3; default: stage = 1 }
            steps.stringValue = String(format: NSLocalizedString("UpdateStepFormat", comment: "Update step"), stage)
            progressLabel.textColor = .secondaryLabelColor; progress.isIndeterminate = true
            actionButton.title = NSLocalizedString("CancelAction", comment: "Cancel update")
            switch state {
            case .pending: progressLabel.stringValue = NSLocalizedString("WaitingUpdateStatus", comment: "Queued")
            case .initializing: progressLabel.stringValue = NSLocalizedString("InitializingUpdateStatus", comment: "Preparing")
            case .downloading(let received, let total):
                if total > 0 {
                    progress.isIndeterminate = false; progress.doubleValue = min(1, Double(received) / Double(total))
                    progressLabel.stringValue = "\(Int(progress.doubleValue * 100)) % · " + String(format: NSLocalizedString("DownloadingUpdateStatus", comment: "Bytes received"), ByteCountFormatter.string(fromByteCount: received, countStyle: .file), ByteCountFormatter.string(fromByteCount: total, countStyle: .file))
                } else { progressLabel.stringValue = NSLocalizedString("DownloadingUnknownStatus", comment: "Downloading") }
            case .extracting(let fraction): progress.isIndeterminate = false; progress.doubleValue = min(1, max(0, fraction)); progressLabel.stringValue = NSLocalizedString("ExtractingUpdateStatus", comment: "Extracting")
            case .installing: actionButton.isEnabled = false; progressLabel.stringValue = NSLocalizedString("InstallingUpdateStatus", comment: "Installing")
            case .validating: actionButton.isEnabled = false; progressLabel.stringValue = NSLocalizedString("ValidatingUpdateStatus", comment: "Validating")
            case .cancelling: actionButton.isEnabled = false; progressLabel.stringValue = NSLocalizedString("CancellingUpdateStatus", comment: "Cancelling")
            default: break
            }
            if progress.isIndeterminate { progress.startAnimation(nil) }
        }
        actionButton.setAccessibilityLabel([actionButton.title, destination.isHidden ? nil : destination.stringValue].compactMap { $0 }.joined(separator: " "))
        progress.setAccessibilityLabel(progressLabel.stringValue)
    }
    @objc private func performPrimaryAction(_ sender: Any?) {
        guard let app else { return }
        switch state {
        case .none:
            switch actionPresentation?.action {
            case .refresh: UpdateCheckCoordinator.shared.refresh(app)
            case .update: app.performUpdate()
            default: app.open()
            }
        case .error:
            if app.isCachedResult || (!app.usesBuiltInUpdater && app.externalUpdaterName == nil) { UpdateCheckCoordinator.shared.refresh(app) }
            else { app.performUpdate() }
        case .installing, .validating, .cancelling: break
        default: app.cancelUpdate()
        }
    }
    @objc private func snooze(_ sender: Any?) {
        guard let app else { return }
        UpdateCheckCoordinator.shared.snooze(app, until: app.isSnoozed ? nil : Calendar.current.date(byAdding: .day, value: 1, to: Date()))
    }
    @objc private func acknowledgePublisher(_ sender: Any?) {
        guard let app else { return }
        UpdateCheckCoordinator.shared.acknowledgePublisher(of: app)
    }
    @objc private func recheck(_ sender: Any?) {
        guard let app else { return }; UpdateCheckCoordinator.shared.refresh(app)
    }
    @objc private func openStoreAlternative(_ sender: Any?) {
        guard let app, AppStoreAlternativeResolver.isEligible(app), let entry = storeAlternative,
              entry.bundleIdentifier == app.bundleIdentifier else { return }
        if !NSWorkspace.shared.open(entry.pageURL) {
            let alert = NSAlert()
            alert.messageText = NSLocalizedString("StoreAlternativeOpenError", comment: "Cannot open App Store")
            if let window = view.window { alert.beginSheetModal(for: window) } else { alert.runModal() }
        }
    }
}

private final class DetailDocumentView: NSView {
    override var isFlipped: Bool { true }
}

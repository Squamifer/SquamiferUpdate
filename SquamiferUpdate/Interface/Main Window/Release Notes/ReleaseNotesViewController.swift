//
//  UpdateDetailsViewController.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-15. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

/// A quiet, native detail pane. The only prominent action names what will actually happen.
final class ReleaseNotesViewController: NSViewController {
    private let icon = NSImageView()
    private let name = NSTextField(wrappingLabelWithString: "")
    private let source = NSTextField(labelWithString: "")
    private let versions = NSTextField(labelWithString: "")
    private let actionButton = NSButton()
    private let destination = NSTextField(labelWithString: "")
    private let storeAlternativeButton = NSButton()
    private let storeAlternativeExplanation = NSTextField(wrappingLabelWithString: "")
    private let storeAlternativeGroup = NSStackView()
    private let explanation = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()
    private let progressLabel = NSTextField(wrappingLabelWithString: "")
    private let notesTitle = NSTextField(labelWithString: NSLocalizedString("Design_WhatsNew", comment: "Release notes heading"))
    private let date = NSTextField(labelWithString: "")
    private let notes = NSTextView()
    private let scroll = NSScrollView()
    private let body = NSStackView()
    private let empty = NSStackView()
    private let releaseNotesProvider = ReleaseNotesProvider()
    private var requestID = UUID()
    private var loadingTask: DispatchWorkItem?
    private var state = UpdateOperation.ProgressState.none
    private(set) var app: App?
    private var actionPresentation: UpdateActionPresentation?
    private let storeResolver: AppStoreAlternativeResolver
    private var storeLookupTask: Task<Void, Never>?
    private var storeAlternative: AppStoreEntry?

    init(storeResolver: AppStoreAlternativeResolver = .shared) {
        self.storeResolver = storeResolver
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) {
        storeResolver = .shared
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
        versions.lineBreakMode = .byTruncatingTail

        actionButton.bezelStyle = .glass
        actionButton.controlSize = .large
        actionButton.font = .systemFont(ofSize: 14, weight: .semibold)
        actionButton.target = self; actionButton.action = #selector(performPrimaryAction(_:))
        actionButton.identifier = .init("detail.primaryAction")
        actionButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
        destination.font = .systemFont(ofSize: 11); destination.textColor = .secondaryLabelColor
        destination.identifier = .init("detail.actionDestination")
        let actionGroup = NSStackView(views: [actionButton, destination]); actionGroup.orientation = .vertical; actionGroup.alignment = .centerX; actionGroup.spacing = 5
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
        explanation.font = .systemFont(ofSize: 12); explanation.textColor = .secondaryLabelColor
        explanation.maximumNumberOfLines = 3
        progress.style = .bar; progress.minValue = 0; progress.maxValue = 1
        progressLabel.font = .systemFont(ofSize: 12); progressLabel.textColor = .secondaryLabelColor; progressLabel.isSelectable = true
        progressLabel.maximumNumberOfLines = 3
        notesTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        date.font = .systemFont(ofSize: 11); date.textColor = .secondaryLabelColor
        let notesHeader = NSStackView(views: [notesTitle, NSView(), date]); notesHeader.orientation = .horizontal; notesHeader.alignment = .firstBaseline
        let separator = NSBox(); separator.boxType = .separator

        body.orientation = .vertical; body.alignment = .leading; body.spacing = 12
        for child in [header, versions, actionGroup, explanation, storeAlternativeGroup, progress, progressLabel, separator, notesHeader] {
            body.addArrangedSubview(child)
            if child !== actionGroup { child.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true }
        }
        body.setCustomSpacing(18, after: versions)
        body.setCustomSpacing(22, after: progressLabel)
        body.setCustomSpacing(20, after: separator)

        notes.isEditable = false; notes.isSelectable = true; notes.isRichText = false
        notes.drawsBackground = false; notes.font = .systemFont(ofSize: 14); notes.textColor = .labelColor
        notes.isVerticallyResizable = true; notes.isHorizontallyResizable = false
        notes.autoresizingMask = [.width]; notes.textContainer?.widthTracksTextView = true
        notes.textContainer?.lineFragmentPadding = 0
        notes.textContainerInset = NSSize(width: 0, height: 8)
        notes.minSize = .zero; notes.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        notes.setAccessibilityLabel(NSLocalizedString("Design_WhatsNew", comment: "Release notes"))
        scroll.documentView = notes; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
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

        for child in [body, scroll, empty] { child.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(child) }
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            body.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 30), body.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -30),
            scroll.topAnchor.constraint(equalTo: body.bottomAnchor, constant: 8), scroll.leadingAnchor.constraint(equalTo: body.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: body.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            empty.centerXAnchor.constraint(equalTo: view.centerXAnchor), empty.centerYAnchor.constraint(equalTo: view.centerYAnchor), empty.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -60)
        ])
    }

    func display(releaseNotesFor newApp: App?) {
        guard isViewLoaded else { _ = view; display(releaseNotesFor: newApp); return }
        if let app { UpdateQueue.shared.removeObserver(self, for: app.identifier) }
        requestID = UUID(); let request = requestID
        loadingTask?.cancel()
        storeLookupTask?.cancel(); storeLookupTask = nil
        storeAlternative = nil; storeAlternativeGroup.isHidden = true
        app = newApp
        body.isHidden = newApp == nil; scroll.isHidden = newApp == nil; empty.isHidden = newApp != nil
        guard let app = newApp else { return }
        actionPresentation = UpdateActionPresentation(app: app)
        name.stringValue = app.name
        source.stringValue = app.source == .homebrew && !app.usesBuiltInUpdater ? NSLocalizedString("Design_HomebrewCatalog", comment: "Version catalog only") : (app.source.sourceName ?? NSLocalizedString("UnknownSource", comment: "Unknown source"))
        source.toolTip = app.fileURL.path
        versions.stringValue = app.localizedVersionInformation?.combined(includeNew: app.updateAvailable) ?? HistoryEntry.version(app.version)
        versions.toolTip = versions.stringValue
        icon.image = nil
        IconCache.shared.icon(for: app) { [weak self] image in
            guard let self, self.requestID == request else { return }; self.icon.image = image
        }
        date.stringValue = app.latestUpdateDate?.formatted(date: .abbreviated, time: .omitted) ?? ""
        if app.hasCheckError { explanation.stringValue = app.error?.localizedDescription ?? "" }
        else if app.updateAvailable && app.source == .appStore { explanation.stringValue = NSLocalizedString("Design_AppStoreExplanation", comment: "Manual App Store update") }
        else if app.updateAvailable && app.capability == .checkOnly { explanation.stringValue = NSLocalizedString("Design_CheckOnlyExplanation", comment: "No integrated installer") }
        else if !app.hasUpdateInformation { explanation.stringValue = NSLocalizedString("Design_UnverifiedExplanation", comment: "Unknown update status") }
        else { explanation.stringValue = "" }
        explanation.isHidden = explanation.stringValue.isEmpty
        if AppStoreAlternativeResolver.isEligible(app) {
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
        notes.string = ""
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.requestID == request else { return }
            self.setNotes(NSLocalizedString("Design_LoadingNotes", comment: "Loading release notes"), secondary: true)
        }
        loadingTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(180), execute: task)
        releaseNotesProvider.releaseNotes(for: app) { [weak self] result in
            guard let self, self.requestID == request else { return }
            self.loadingTask?.cancel()
            switch result {
            case .success(let text): self.setNotes(text.string, secondary: false)
            case .failure(let error):
                if case UpdateError.releaseNotesUnavailable = error {
                    self.setNotes(NSLocalizedString("Design_NoNotes", comment: "No release notes"), secondary: true)
                } else {
                    self.setNotes(String(format: NSLocalizedString("Design_NotesError", comment: "Release notes loading error"), error.localizedDescription), secondary: true)
                }
            }
        }
        render(UpdateQueue.shared.state(for: app.identifier))
        UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] state in
            guard self?.requestID == request else { return }
            self?.render(state)
        }
    }

    private func setNotes(_ text: String, secondary: Bool) {
        let paragraph = NSMutableParagraphStyle(); paragraph.lineSpacing = 5; paragraph.paragraphSpacing = 10
        notes.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: secondary ? NSColor.secondaryLabelColor : NSColor.labelColor, .paragraphStyle: paragraph]))
        notes.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }

    private func render(_ state: UpdateOperation.ProgressState) {
        self.state = state
        actionButton.isEnabled = true; progress.isHidden = true; progressLabel.isHidden = true
        destination.stringValue = actionPresentation?.subtitle ?? ""
        destination.isHidden = destination.stringValue.isEmpty
        actionButton.title = actionPresentation?.title ?? ""
        progress.stopAnimation(nil)
        switch state {
        case .none: break
        case .error(let error):
            actionButton.title = NSLocalizedString("RetryAction", comment: "Retry")
            progressLabel.stringValue = error.localizedDescription; progressLabel.textColor = .systemOrange; progressLabel.isHidden = false
        default:
            destination.isHidden = true; progress.isHidden = false; progressLabel.isHidden = false
            progressLabel.textColor = .secondaryLabelColor; progress.isIndeterminate = true
            actionButton.title = NSLocalizedString("CancelAction", comment: "Cancel update")
            switch state {
            case .pending: progressLabel.stringValue = NSLocalizedString("WaitingUpdateStatus", comment: "Queued")
            case .initializing: progressLabel.stringValue = NSLocalizedString("InitializingUpdateStatus", comment: "Preparing")
            case .downloading(let received, let total):
                if total > 0 {
                    progress.isIndeterminate = false; progress.doubleValue = min(1, Double(received) / Double(total))
                    progressLabel.stringValue = String(format: NSLocalizedString("DownloadingUpdateStatus", comment: "Bytes received"), ByteCountFormatter.string(fromByteCount: received, countStyle: .file), ByteCountFormatter.string(fromByteCount: total, countStyle: .file))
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
            if actionPresentation?.action == .update { app.performUpdate() } else { app.open() }
        case .error: app.performUpdate()
        case .installing, .validating, .cancelling: break
        default: app.cancelUpdate()
        }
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

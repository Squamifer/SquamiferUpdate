// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

@MainActor private func brewText(_ key: String) -> String { NSLocalizedString(key, comment: "Homebrew setup") }
@MainActor private func brewButton(_ key: String, id: String, target: AnyObject, action: Selector) -> NSButton {
    let button = NSButton(title: brewText(key), target: target, action: action)
    button.bezelStyle = .glass; button.identifier = .init(id)
    button.setContentCompressionResistancePriority(.required, for: .horizontal)
    button.setAccessibilityLabel(button.title)
    return button
}

@MainActor class HomebrewObservedViewController: NSViewController {
    let setup: HomebrewSetupController
    private var observer: NSObjectProtocol?
    init(setup: HomebrewSetupController) { self.setup = setup; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("Use init(setup:)") }
    override func viewDidLoad() {
        super.viewDidLoad()
        observer = NotificationCenter.default.addObserver(forName: HomebrewSetupController.didChange, object: setup, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.render() }
        }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    func render() {}
    @objc func configureHomebrew() {
        guard presentedViewControllers?.contains(where: { $0 is HomebrewSetupViewController }) != true else { return }
        presentAsSheet(HomebrewSetupViewController(setup: setup))
        switch setup.state {
        case .missing, .failed: if setup.canInstall { setup.install() }
        default: break
        }
    }
    @objc func recheckHomebrew() { Task { await setup.refreshAvailability() } }
    @objc func openHomebrewDocumentation() { NSWorkspace.shared.open(HomebrewSetupPolicy.documentationURL) }
}

@MainActor private final class HomebrewBannerView: NSView {
    let heading = NSTextField(labelWithString: "")
    let explanation = NSTextField(wrappingLabelWithString: "")
    let install = NSButton()
    let hide = NSButton()
    private let icon = NSImageView()
    private let separator = NSBox()
    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 960, height: 80))
        identifier = .init("homebrew.banner")
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        explanation.font = .systemFont(ofSize: 12); explanation.textColor = .secondaryLabelColor
        explanation.identifier = .init("homebrew.banner.explanation")
        icon.image = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil); icon.contentTintColor = .secondaryLabelColor
        separator.boxType = .separator
        for item in [icon, heading, explanation, install, hide, separator] { addSubview(item) }
    }
    required init?(coder: NSCoder) { fatalError("Use init()") }
    private func metrics(for width: CGFloat) -> (install: CGFloat, hide: CGFloat, text: CGFloat, heading: CGFloat, body: CGFloat) {
        let installWidth = max(100, install.intrinsicContentSize.width), hideWidth = max(44, hide.intrinsicContentSize.width)
        let textWidth = max(120, width - 40 - 24 - 28 - installWidth - hideWidth - 8)
        explanation.preferredMaxLayoutWidth = textWidth
        let bodyHeight = ceil(explanation.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: textWidth, height: 1000)).height ?? 30)
        return (installWidth, hideWidth, textWidth, ceil(heading.intrinsicContentSize.height), bodyHeight)
    }
    func height(for width: CGFloat) -> CGFloat {
        let sizes = metrics(for: width)
        return max(80, 29 + sizes.heading + 4 + sizes.body)
    }
    override func layout() {
        super.layout()
        let sizes = metrics(for: bounds.width)
        let buttonHeight = max(24, install.intrinsicContentSize.height)
        icon.frame = NSRect(x: 20, y: (bounds.height - 24) / 2, width: 24, height: 24)
        heading.frame = NSRect(x: 58, y: bounds.height - 14 - sizes.heading, width: sizes.text, height: sizes.heading)
        explanation.frame = NSRect(x: 58, y: heading.frame.minY - 4 - sizes.body, width: sizes.text, height: sizes.body)
        hide.frame = NSRect(x: bounds.width - 20 - sizes.hide, y: (bounds.height - buttonHeight) / 2, width: sizes.hide, height: buttonHeight)
        install.frame = NSRect(x: hide.frame.minX - 8 - sizes.install, y: hide.frame.minY, width: sizes.install, height: buttonHeight)
        separator.frame = NSRect(x: 0, y: 0, width: bounds.width, height: 1)
    }
}

/// The window owns this view's size; child layout must never shrink the content view to its fitting size.
@MainActor private final class HomebrewSetupContainerView: NSView {
    let banner: NSView
    let panels = NSView()
    var suggestionVisible = false { didSet { needsLayout = true } }
    init(banner: NSView, panels: NSView) {
        self.banner = banner
        super.init(frame: NSRect(x: 0, y: 0, width: 960, height: 660))
        self.panels.frame = bounds
        addSubview(self.panels)
        panels.translatesAutoresizingMaskIntoConstraints = false
        self.panels.addSubview(panels)
        NSLayoutConstraint.activate([
            panels.topAnchor.constraint(equalTo: self.panels.topAnchor), panels.bottomAnchor.constraint(equalTo: self.panels.bottomAnchor),
            panels.leadingAnchor.constraint(equalTo: self.panels.leadingAnchor), panels.trailingAnchor.constraint(equalTo: self.panels.trailingAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError("Use init(banner:panels:)") }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); needsLayout = true }
    override func layout() {
        super.layout()
        let top = bounds.maxY - safeAreaInsets.top
        let bannerHeight = (banner as? HomebrewBannerView)?.height(for: bounds.width) ?? 80
        let occupiedHeight = suggestionVisible ? bannerHeight : 0
        banner.frame = NSRect(x: 0, y: top - bannerHeight, width: bounds.width, height: bannerHeight)
        panels.frame = NSRect(x: 0, y: bounds.minY, width: bounds.width, height: max(0, top - occupiedHeight - bounds.minY))
        banner.needsLayout = true
    }
}

/// Adds one compact row while keeping the original split controller and its selection alive.
@MainActor final class HomebrewSetupRootViewController: HomebrewObservedViewController {
    let split: NSSplitViewController
    private let banner = HomebrewBannerView()
    private var bannerTitle: NSTextField { banner.heading }
    private var explanation: NSTextField { banner.explanation }
    private var install: NSButton { banner.install }
    init(split: NSSplitViewController, setup: HomebrewSetupController) { self.split = split; super.init(setup: setup) }
    required init?(coder: NSCoder) { fatalError("Use init(split:setup:)") }
    override func loadView() { view = HomebrewSetupContainerView(banner: banner, panels: split.view) }
    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(split)
        install.title = brewText("BrewSetupInstall"); install.bezelStyle = .glass
        install.identifier = .init("homebrew.install"); install.target = self; install.action = #selector(configureHomebrew)
        banner.hide.title = brewText("BrewSetupHide"); banner.hide.bezelStyle = .accessoryBarAction; banner.hide.isBordered = false
        banner.hide.identifier = .init("homebrew.hide"); banner.hide.target = self; banner.hide.action = #selector(hideSuggestion)
        view.addSubview(banner)
        render()
    }
    override func render() {
        banner.isHidden = !setup.showSuggestion
        (view as? HomebrewSetupContainerView)?.suggestionVisible = !banner.isHidden
        bannerTitle.stringValue = brewText("BrewSetupBannerTitle")
        explanation.stringValue = brewText("BrewSetupBannerBody")
        switch setup.state {
        case .preparing, .downloading, .verifying: install.title = brewText("BrewSetupViewProgress")
        case .awaitingInstaller: bannerTitle.stringValue = brewText("BrewSetupAwaitingTitle"); install.title = brewText("BrewSetupViewProgress")
        case .failed(let message): bannerTitle.stringValue = brewText("BrewSetupNeedsAttention"); explanation.stringValue = message; install.title = brewText("BrewSetupConfigure")
        default: install.title = brewText("BrewSetupInstall")
        }
        install.setAccessibilityLabel(install.title)
        banner.needsLayout = true; view.needsLayout = true
    }
    @objc private func hideSuggestion() { setup.setSuggestionHidden(true) }
}

@MainActor final class HomebrewSetupViewController: HomebrewObservedViewController {
    private let heading = NSTextField(labelWithString: "")
    private let message = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()
    private let bytes = NSTextField(labelWithString: "")
    private var primary: NSButton!
    private var cancel: NSButton!
    private var close: NSButton!
    private var retry: NSButton!
    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 560, height: 330)) }
    override func viewDidLoad() {
        super.viewDidLoad()
        heading.font = .systemFont(ofSize: 20, weight: .semibold); heading.identifier = .init("homebrew.heading")
        message.font = .systemFont(ofSize: 13); message.textColor = .secondaryLabelColor; message.isSelectable = true
        message.identifier = .init("homebrew.message")
        progress.style = .bar; progress.identifier = .init("homebrew.progress")
        bytes.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular); bytes.textColor = .secondaryLabelColor; bytes.identifier = .init("homebrew.bytes")
        let docs = brewButton("BrewSetupDocumentation", id: "homebrew.documentation", target: self, action: #selector(openHomebrewDocumentation))
        docs.bezelStyle = .accessoryBarAction; docs.isBordered = false
        let body = NSStackView(views: [heading, message, progress, bytes, docs]); body.orientation = .vertical; body.alignment = .leading; body.spacing = 16
        body.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(body)
        message.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true; progress.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true
        primary = brewButton("BrewSetupInstall", id: "homebrew.primary", target: self, action: #selector(primaryAction))
        primary.keyEquivalent = "\r"
        cancel = brewButton("BrewSetupCancel", id: "homebrew.cancel", target: self, action: #selector(cancelPreparation)); cancel.keyEquivalent = "\u{1b}"
        close = brewButton("BrewSetupClose", id: "homebrew.close", target: self, action: #selector(closeSheet)); close.keyEquivalent = "\u{1b}"
        retry = brewButton("BrewSetupRetryInstall", id: "homebrew.retry", target: self, action: #selector(retryInstallation))
        let buttons = NSStackView(views: [retry, cancel, close, primary]); buttons.spacing = 10; buttons.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(buttons)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: view.topAnchor, constant: 28), body.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            body.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            buttons.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24), buttons.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -24),
            body.bottomAnchor.constraint(lessThanOrEqualTo: buttons.topAnchor, constant: -20)
        ])
        render()
    }
    override func render() {
        heading.stringValue = brewText("BrewSetupTitle")
        message.stringValue = brewText("BrewSetupPrepareBody")
        progress.isHidden = false; bytes.isHidden = true
        let indeterminate: Bool
        if case .downloading(_, let total) = setup.state, let total, total > 0 { indeterminate = false } else { indeterminate = true }
        if progress.isIndeterminate != indeterminate { progress.stopAnimation(nil); progress.isIndeterminate = indeterminate }
        primary.isHidden = true; primary.isEnabled = true; primary.title = brewText("BrewSetupRecheck")
        cancel.isHidden = !setup.canCancel; close.isHidden = setup.canCancel; retry.isHidden = true
        switch setup.state {
        case .checking: message.stringValue = brewText("BrewSetupChecking")
        case .missing:
            progress.isHidden = true; primary.isHidden = false; primary.title = brewText("BrewSetupInstall"); primary.isEnabled = setup.canInstall
        case .preparing: break
        case .downloading(let received, let total):
            heading.stringValue = brewText("BrewSetupDownloading")
            if let total, total > 0 { progress.minValue = 0; progress.maxValue = 100; progress.doubleValue = min(100, max(0, Double(received) / Double(total) * 100)) }
            bytes.isHidden = false
            let formatter = ByteCountFormatter(); formatter.countStyle = .file
            bytes.stringValue = formatter.string(fromByteCount: received) + (total.map { " / " + formatter.string(fromByteCount: $0) } ?? "")
        case .verifying: heading.stringValue = brewText("BrewSetupVerifying")
        case .awaitingInstaller:
            heading.stringValue = brewText("BrewSetupAwaitingTitle"); message.stringValue = brewText("BrewSetupAwaitingBody")
            progress.isHidden = true; primary.isHidden = false; retry.isHidden = !setup.canInstall
        case .available(_, let version):
            heading.stringValue = brewText("BrewSetupAvailable")
            message.stringValue = String(format: brewText("BrewSetupAvailableBody"), version)
            progress.isHidden = true
        case .failed(let failure):
            heading.stringValue = brewText("BrewSetupNeedsAttention"); message.stringValue = failure
            progress.isHidden = true; primary.isHidden = false
            if setup.canInstall { primary.title = brewText("BrewSetupRetry") }
        }
        if progress.isHidden || !progress.isIndeterminate { progress.stopAnimation(nil) } else { progress.startAnimation(nil) }
        primary.setAccessibilityLabel(primary.title)
    }
    @objc private func primaryAction() { if setup.canInstall, setup.state != .awaitingInstaller { setup.install() } else { recheckHomebrew() } }
    @objc private func retryInstallation() { setup.install() }
    @objc private func cancelPreparation() { setup.cancel() }
    @objc private func closeSheet() { dismiss(nil) }
}

@MainActor final class HomebrewSettingsViewController: HomebrewObservedViewController {
    private let status = NSTextField(wrappingLabelWithString: "")
    private let suggestion = NSButton(checkboxWithTitle: brewText("BrewSetupSuggest"), target: nil, action: nil)
    private var configure: NSButton!
    override func loadView() { view = NSView(frame: NSRect(x: 0, y: 0, width: 540, height: 330)) }
    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = NSTextField(labelWithString: "Homebrew"); heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let body = NSTextField(wrappingLabelWithString: brewText("BrewSetupSettingsBody")); body.font = .systemFont(ofSize: 13); body.textColor = .secondaryLabelColor
        status.identifier = .init("homebrew.status"); status.isSelectable = true; status.font = .systemFont(ofSize: 12)
        configure = brewButton("BrewSetupConfigure", id: "homebrew.configure", target: self, action: #selector(configureHomebrew))
        let recheck = brewButton("BrewSetupRecheck", id: "homebrew.recheck", target: self, action: #selector(recheckHomebrew))
        let docs = brewButton("BrewSetupDocumentation", id: "homebrew.documentation", target: self, action: #selector(openHomebrewDocumentation))
        let actions = NSStackView(views: [configure, recheck, docs]); actions.spacing = 8
        suggestion.identifier = .init("homebrew.suggestion"); suggestion.target = self; suggestion.action = #selector(toggleSuggestion)
        let stack = NSStackView(views: [heading, body, status, actions, suggestion]); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        body.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true; status.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 24), stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)])
        render()
    }
    override func render() {
        suggestion.state = setup.suggestionHidden ? .off : .on
        configure.isHidden = false; configure.isEnabled = true
        switch setup.state {
        case .available(let executable, let version): status.stringValue = "Homebrew \(version) · \(executable.path)"; configure.isHidden = true
        case .checking: status.stringValue = brewText("BrewSetupChecking"); configure.isEnabled = false
        case .missing: status.stringValue = brewText("BrewSetupMissing")
        case .awaitingInstaller: status.stringValue = brewText("BrewSetupAwaitingTitle")
        case .failed(let message): status.stringValue = message
        default: status.stringValue = brewText("BrewSetupViewProgress")
        }
    }
    @objc private func toggleSuggestion() { setup.setSuggestionHidden(suggestion.state != .on) }
}

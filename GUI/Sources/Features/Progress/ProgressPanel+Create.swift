// ProgressPanel+Create.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 28.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: ProgressPanel construction and Auto Layout constraints.

import AppKit

// MARK: - Create Panel

extension ProgressPanel {
    // MARK: - Create Panel
    func createPanel() {
        let a = appearance
        let panel = ProgressPanelWindow(
            contentRect: NSRect(x: 0, y: 0, width: a.panelWidth, height: a.panelHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: true
        )
        configurePanel(panel)
        guard let contentView = panel.contentView else { return }
        let containerView = makeContainerView()
        let backgroundView = makeBackgroundEffectView()
        contentView.addSubview(containerView)
        containerView.addSubview(backgroundView, positioned: .below, relativeTo: nil)
        container = containerView
        backgroundEffectView = backgroundView
        pinContainer(containerView, backgroundView: backgroundView, contentView: contentView)
        addHeader(to: containerView, appearance: a)
        addProgressBar(to: containerView)
        addLogView(to: containerView)
        addAutoCloseCheckbox(to: containerView)
        addActionButton(to: containerView)
        activateMainConstraints(containerView: containerView)
        self.panel = panel
        configureContainerAppearance()
        configureLogContainerAppearance()
    }

    // MARK: - Configure Panel
    func configurePanel(_ panel: NSPanel) {
        panel.becomesKeyOnlyIfNeeded = false
        WindowPresentationPolicy.apply(isBackground ? .backgroundProgress : .progress, to: panel)
        if isBackground { panel.isExcludedFromWindowsMenu = false }
        panel.hasShadow = true
        panel.isOpaque = false
        // Background dragging steals clicks from the action button and the log
        // text view (mouseDownCanMoveWindow defaults to true for non-opaque
        // views); the header drag handle in ProgressPanelWindow replaces it.
        panel.isMovableByWindowBackground = false
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.backgroundColor = .clear
        panel.acceptsMouseMovedEvents = true
        panel.minSize = NSSize(width: ProgressPanelAppearance.defaultMinWidth, height: Layout.minimumPanelHeight)
        if let progressPanel = panel as? ProgressPanelWindow {
            progressPanel.onInteraction = { [weak self] in
                self?.registerUserInteraction(source: "window")
            }
            progressPanel.headerDragRect = { [weak self] in
                self?.headerDragRectInWindowCoordinates()
            }
            progressPanel.onPrimaryMouseDown = { [weak self] event in
                Task { @MainActor in
                    self?.handlePanelMouseDownFallback(event)
                }
            }
            progressPanel.onPrimaryMouseUp = { [weak self] event in
                Task { @MainActor in
                    self?.handlePanelMouseUpFallback(event)
                }
            }
        }
        panel.delegate = self
    }

    // MARK: - Header Drag Rect
    /// Drag handle covering the header block (icon, title, status label) in window
    /// base coordinates. The block holds no interactive controls, so dragging here
    /// never conflicts with the action button, checkbox, or log text selection.
    func headerDragRectInWindowCoordinates() -> NSRect? {
        guard let container, let statusLabel else { return nil }
        let statusFrame = statusLabel.convert(statusLabel.bounds, to: container)
        let dragBottom = statusFrame.minY - Layout.statusTopSpacing
        let dragRect = NSRect(
            x: container.bounds.minX,
            y: dragBottom,
            width: container.bounds.width,
            height: container.bounds.maxY - dragBottom
        )
        return container.convert(dragRect, to: nil)
    }

    // MARK: - Add Header
    func addHeader(to containerView: NSView, appearance: ProgressPanelAppearance) {
        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.image = NSImage(systemSymbolName: "archivebox.fill", accessibilityDescription: "Progress")
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        icon.contentTintColor = .controlAccentColor
        containerView.addSubview(icon)
        iconView = icon
        let title = makeLabel(font: appearance.titleFont, color: appearance.titleColor)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.setAccessibilityLabel("Operation")
        containerView.addSubview(title)
        titleLabel = title
        let status = makeLabel(font: appearance.statusFont, color: appearance.statusColor)
        // Multi-line for large operations (file ops pass up to 3 lines); the
        // constraint chain lets the bar and log shift down accordingly.
        status.maximumNumberOfLines = 3
        status.lineBreakMode = .byTruncatingMiddle
        status.cell?.truncatesLastVisibleLine = true
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        status.setAccessibilityLabel("Operation status")
        containerView.addSubview(status)
        statusLabel = status
    }

    // MARK: - Add Progress Bar
    func addProgressBar(to containerView: NSView) {
        let progress = GradientProgressBar()
        progress.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(progress)
        progressIndicator = progress
    }

    // MARK: - Add Log View
    func addLogView(to containerView: NSView) {
        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.wantsLayer = true
        let logEffectView = makeLogEffectView()
        scrollView.addSubview(logEffectView, positioned: .below, relativeTo: nil)
        logBackgroundEffectView = logEffectView
        let textView = CopyableTextView()
        textView.frame = NSRect(origin: .zero, size: scrollView.contentSize)
        textView.configureForProgressLog(insets: Layout.logInset, linePadding: Layout.logLinePadding)
        let menu = NSMenu()
        let copyItem = menu.addItem(withTitle: "Copy All", action: #selector(copyAll), keyEquivalent: "")
        copyItem.image = ContextMenuIcon.image("doc.on.doc")
        textView.menu = menu
        scrollView.documentView = textView
        containerView.addSubview(scrollView)
        self.scrollView = scrollView
        logTextView = textView
        pinLogBackground(logEffectView, to: scrollView)
    }

    // MARK: - Add Auto Close Checkbox
    func addAutoCloseCheckbox(to containerView: NSView) {
        let checkbox = NSButton(checkboxWithTitle: "Close automatically", target: self, action: #selector(autoCloseCheckboxChanged))
        checkbox.translatesAutoresizingMaskIntoConstraints = false
        checkbox.controlSize = .small
        checkbox.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        checkbox.state = appearance.autoCloseEnabled ? .on : .off
        checkbox.setAccessibilityHelp("Automatically close file operation progress and result windows")
        checkbox.setAccessibilityLabel("Close operation window automatically")
        containerView.addSubview(checkbox)
        autoCloseCheckbox = checkbox
    }

    // MARK: - Add Action Button
    func addActionButton(to containerView: NSView) {
        let button = ProgressActionButton()
        button.translatesAutoresizingMaskIntoConstraints = false
        button.title = "Cancel"
        button.setAccessibilityLabel("Cancel operation")
        button.target = self
        button.action = #selector(actionButtonTapped)
        containerView.addSubview(button)
        actionButton = button
        applyActionButtonStyle(.cancel)
    }
}

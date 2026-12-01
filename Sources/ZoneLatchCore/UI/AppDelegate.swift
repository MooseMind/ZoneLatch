import AppKit
import Combine
import SwiftUI

public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var dragMonitor: WindowDragMonitor!
    private var cancellables = Set<AnyCancellable>()

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        setupServices()

        ZoneLogger.shared.info("ZoneLatch launched (Trusted=\(AccessibilityService.shared.isAccessibilityTrusted)).")

        if let whatsNew = UpdateChecker.pendingWhatsNewNotes() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                Task { @MainActor in
                    ReleaseNotesWindowController.shared.present(mode: .whatsNew(version: whatsNew.version, notes: whatsNew.notes))
                }
            }
        }

        // Prompt politely on first launch if Accessibility is not yet granted
        if !AccessibilityService.shared.isAccessibilityTrusted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.togglePopover(nil)
            }
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        dragMonitor?.stop()
        GlobalHotkeyManager.shared.unregisterAll()
    }

    // MARK: - Menu Bar Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        button.image = makeStatusBarTemplateImage()
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "ZoneLatch — FancyZones for macOS"
    }

    private func makeStatusBarTemplateImage() -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        if let sym = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "ZoneLatch")?
            .withSymbolConfiguration(config) {
            sym.isTemplate = true
            return sym
        }
        let fallback = NSImage(size: NSSize(width: 18, height: 14))
        fallback.lockFocus()
        NSColor.black.setStroke()
        let outer = NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 16, height: 12), xRadius: 2.5, yRadius: 2.5)
        outer.lineWidth = 1.4
        outer.stroke()
        NSBezierPath.strokeLine(from: NSPoint(x: 6, y: 1), to: NSPoint(x: 6, y: 13))
        NSBezierPath.strokeLine(from: NSPoint(x: 12, y: 1), to: NSPoint(x: 12, y: 13))
        fallback.unlockFocus()
        fallback.isTemplate = true
        return fallback
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        let rootView = MenuBarPopoverView(
            onOpenEditor: { layout in
                LayoutEditorWindowController.shared.present(initialLayout: layout)
            },
            onOpenSettings: {
                SettingsWindowController.shared.present()
            },
            onOpenUpdate: { release in
                Task { @MainActor in
                    ReleaseNotesWindowController.shared.present(mode: .updateAvailable(release))
                }
            },
            onDismissPopover: { [weak self] in
                self?.popover.performClose(nil)
            }
        )
        popover.contentViewController = NSHostingController(rootView: rootView)
    }

    // MARK: - Core Services Wiring

    private func setupServices() {
        var initialConfig = ConfigStore.shared.config
        if initialConfig.syncConnectedDisplays(ScreenGeometry.currentDisplays()) {
            ConfigStore.shared.config = initialConfig
        }

        if initialConfig.launchAtLogin && !LaunchAtLoginManager.shared.isEnabled {
            LaunchAtLoginManager.shared.setEnabled(true)
        }

        dragMonitor = WindowDragMonitor(
            configStore: .shared,
            accessibility: .shared,
            overlayPresenter: ZoneOverlayController.shared
        )
        dragMonitor.start()

        GlobalHotkeyManager.shared.onAction = { action in
            switch action {
            case .zone1, .zone2, .zone3, .zone4, .zone5, .zone6, .zone7, .zone8, .zone9:
                ZoneLatchCoordinator.shared.snapFocusedWindow(toZoneNumber: Int(action.rawValue))
            case .nextZone:
                ZoneLatchCoordinator.shared.cycleFocusedWindowZone(delta: 1)
            case .previousZone:
                ZoneLatchCoordinator.shared.cycleFocusedWindowZone(delta: -1)
            case .maximize:
                ZoneLatchCoordinator.shared.maximizeFocusedWindow()
            case .restore:
                ZoneLatchCoordinator.shared.restoreOrCenterFocusedWindow()
            case .openLayoutEditor:
                if let win = LayoutEditorWindowController.shared.window, win.isVisible {
                    win.close()
                } else {
                    LayoutEditorWindowController.shared.present()
                }
            case .cycleLayout:
                ZoneLatchCoordinator.shared.cycleActiveLayoutOnCursorDisplay(delta: 1)
            case .nextDisplay:
                ZoneLatchCoordinator.shared.moveFocusedWindowToDisplay(delta: 1)
            }
        }

        GlobalHotkeyManager.shared.reload(from: ConfigStore.shared.config)

        ConfigStore.shared.$config
            .receive(on: DispatchQueue.main)
            .sink { [weak self] updatedConfig in
                GlobalHotkeyManager.shared.reload(from: updatedConfig)
                self?.statusItem.button?.appearsDisabled = !updatedConfig.isEnabled
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            ZoneOverlayController.shared.hideZones()
            let current = ScreenGeometry.currentDisplays()
            var updated = ConfigStore.shared.config
            if updated.syncConnectedDisplays(current) {
                ConfigStore.shared.config = updated
            }
            ZoneLogger.shared.info("Display configuration changed (\(current.count) active displays).")
        }
    }

    // MARK: - Status Item Click & Context Menu

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            presentContextMenu()
        } else {
            togglePopover(sender)
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            popover.performClose(sender)
        } else if let button = statusItem.button {
            _ = AccessibilityService.shared.refreshTrustStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func presentContextMenu() {
        let menu = NSMenu()

        let toggleTitle = ConfigStore.shared.config.isEnabled ? "Disable ZoneLatch" : "Enable ZoneLatch"
        menu.addItem(withTitle: toggleTitle, action: #selector(toggleEnabledMenuAction), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Preview Active Zones", action: #selector(previewZonesMenuAction), keyEquivalent: "")
        menu.addItem(withTitle: "Layout Editor…", action: #selector(openEditorMenuAction), keyEquivalent: "`")
        menu.addItem(withTitle: "Settings…", action: #selector(openSettingsMenuAction), keyEquivalent: ",")
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdatesMenuAction), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open config.json", action: #selector(openConfigMenuAction), keyEquivalent: "")
        menu.addItem(withTitle: "Open Log", action: #selector(openLogMenuAction), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ZoneLatch", action: #selector(quitMenuAction), keyEquivalent: "q")

        for item in menu.items {
            item.target = self
        }
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleEnabledMenuAction() {
        ConfigStore.shared.config.isEnabled.toggle()
    }

    @objc private func previewZonesMenuAction() {
        ZoneOverlayController.shared.previewActiveLayouts(config: ConfigStore.shared.config)
    }

    @objc private func openEditorMenuAction() {
        LayoutEditorWindowController.shared.present()
    }

    @objc private func openSettingsMenuAction() {
        SettingsWindowController.shared.present()
    }

    @objc private func checkForUpdatesMenuAction() {
        SettingsWindowController.shared.present()
        Task { @MainActor in
            await UpdateManager.shared.checkForUpdates(manual: true)
            if let release = UpdateManager.shared.availableUpdate {
                ReleaseNotesWindowController.shared.present(mode: .updateAvailable(release))
            }
        }
    }

    @objc private func openConfigMenuAction() {
        NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.shared.configURL])
    }

    @objc private func openLogMenuAction() {
        NSWorkspace.shared.activateFileViewerSelecting([ZoneLogger.shared.logFileURL])
    }

    @objc private func quitMenuAction() {
        NSApplication.shared.terminate(nil)
    }
}

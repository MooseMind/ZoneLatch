import AppKit
import SwiftUI

public final class SettingsWindowController: NSWindowController {
    public static let shared = SettingsWindowController()

    private init() {
        let rootView = SettingsView()
        let hosting = NSHostingController(rootView: rootView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "ZoneLatch Settings"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.setContentSize(NSSize(width: 620, height: 590))
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func present() {
        LaunchAtLoginManager.shared.refresh()
        _ = AccessibilityService.shared.refreshTrustStatus()
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

public enum SettingsTab: String, CaseIterable, Hashable {
    case dragging
    case displays
    case shortcuts
    case system
}

public struct SettingsView: View {
    @ObservedObject private var configStore: ConfigStore
    @ObservedObject private var accessibility: AccessibilityService = .shared
    @ObservedObject private var launchAtLogin: LaunchAtLoginManager = .shared
    @ObservedObject private var updateManager: UpdateManager = .shared

    private let overrideDisplays: [DisplayDescriptor]?
    private let forceTrustedDisplay: Bool

    @State private var selectedTab: SettingsTab
    @State private var newExcludedBundleID: String = ""
    @State private var connectedDisplays: [DisplayDescriptor]

    public init(
        configStore: ConfigStore = .shared,
        overrideDisplays: [DisplayDescriptor]? = nil,
        initialTab: SettingsTab = .dragging,
        forceTrustedDisplay: Bool = false
    ) {
        self._configStore = ObservedObject(wrappedValue: configStore)
        self.overrideDisplays = overrideDisplays
        self.forceTrustedDisplay = forceTrustedDisplay
        self._selectedTab = State(initialValue: initialTab)
        self._connectedDisplays = State(initialValue: overrideDisplays ?? ScreenGeometry.currentDisplays())
    }

    public var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                Text("Dragging & Span").tag(SettingsTab.dragging)
                Text("Displays").tag(SettingsTab.displays)
                Text("Keyboard").tag(SettingsTab.shortcuts)
                Text("System & Updates").tag(SettingsTab.system)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Divider()

            Group {
                switch selectedTab {
                case .dragging: draggingTab
                case .displays: displaysTab
                case .shortcuts: shortcutsTab
                case .system: appearanceAndAppsTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 620, height: 590)
        .onAppear {
            guard overrideDisplays == nil else { return }
            connectedDisplays = ScreenGeometry.currentDisplays()
            configStore.config.syncConnectedDisplays(connectedDisplays)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            guard overrideDisplays == nil else { return }
            connectedDisplays = ScreenGeometry.currentDisplays()
            configStore.config.syncConnectedDisplays(connectedDisplays)
        }
    }

    // MARK: - Per-Display Profiles Tab

    private var offlineRememberedDisplays: [RememberedDisplay] {
        let connectedFingerprints = Set(connectedDisplays.map(\.hardwareFingerprint))
        let connectedIDs = Set(connectedDisplays.map(\.id))

        // Deduplicate offline monitors by hardwareFingerprint (keep most recently seen)
        var byFingerprint: [String: RememberedDisplay] = [:]
        for entry in configStore.config.rememberedDisplays.values
        where !connectedIDs.contains(entry.id) && !connectedFingerprints.contains(entry.hardwareFingerprint) {
            if let existing = byFingerprint[entry.hardwareFingerprint] {
                if entry.lastSeenAt > existing.lastSeenAt {
                    byFingerprint[entry.hardwareFingerprint] = entry
                }
            } else {
                byFingerprint[entry.hardwareFingerprint] = entry
            }
        }
        return byFingerprint.values.sorted { $0.lastSeenAt > $1.lastSeenAt }
    }

    private func layoutPickerLabel(_ layout: ZoneLayout) -> String {
        layout.name.contains("(\(layout.zones.count))")
            ? layout.name
            : "\(layout.name) (\(layout.zones.count) zones)"
    }

    private var displaysTab: some View {
        Form {
            Section("Connected Displays") {
                ForEach(connectedDisplays) { disp in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(disp.name)
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("\(disp.resolutionSummary)\(disp.isPrimary ? " • Primary" : "")")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("", selection: Binding(
                            get: { configStore.config.activeLayout(for: disp).id },
                            set: { newID in
                                configStore.config.setActiveLayout(newID, for: disp)
                                ZoneOverlayController.shared.previewActiveLayouts(
                                    config: configStore.config,
                                    focusDisplayID: disp.id
                                )
                            }
                        )) {
                            ForEach(configStore.config.allLayouts) { layout in
                                Text(layoutPickerLabel(layout)).tag(layout.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 215)
                    }
                }
            }

            Section("Remembered Disconnected Displays") {
                if offlineRememberedDisplays.isEmpty {
                    Text("Any external monitor or built-in Mac screen you use is automatically remembered here when unplugged, and its layout restores automatically when reconnected (even on a different USB-C port).")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(offlineRememberedDisplays) { item in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color.secondary.opacity(0.45))
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("\(item.lastResolution) • Offline")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("", selection: Binding(
                                get: { configStore.config.activeLayout(forDisplayID: item.id).id },
                                set: { newID in
                                    configStore.config.setActiveLayout(newID, forDisplayID: item.id)
                                }
                            )) {
                                ForEach(configStore.config.allLayouts) { layout in
                                    Text(layoutPickerLabel(layout)).tag(layout.id)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 200)

                            Button(role: .destructive) {
                                configStore.config.forgetDisplay(id: item.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Forget saved profile for \(item.name)")
                        }
                    }
                }
            }

            Section("Fallback Default for Brand-New Monitors") {
                Picker("Default Layout:", selection: $configStore.config.defaultLayoutID) {
                    ForEach(configStore.config.allLayouts) { layout in
                        Text(layoutPickerLabel(layout)).tag(layout.id)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Dragging & Activation Tab

    private var draggingTab: some View {
        Form {
            Section("Window Drag Activation (FancyZones Behavior)") {
                Picker("Show Zones Modifier:", selection: $configStore.config.dragModifier) {
                    ForEach(DragModifierChoice.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }

                Picker("Multi-Zone Span Modifier:", selection: $configStore.config.spanModifier) {
                    ForEach(SpanModifierChoice.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }

                Text("Hold \(configStore.config.dragModifier.shortSymbol) while dragging any window title bar to reveal zones. Add \(configStore.config.spanModifier.shortSymbol) mid-drag to span across multiple zones.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("Advanced Drag Options") {
                Toggle("Span two adjacent zones when hovering on their shared border", isOn: $configStore.config.enableZoneBorderSpanning)
                    .toggleStyle(.checkbox)
                Toggle("Right-click while dragging a window toggles zone snapping", isOn: $configStore.config.rightClickTogglesZonesWhileDragging)
                    .toggleStyle(.checkbox)
                Toggle("Scroll wheel while holding modifier mid-drag cycles active layout", isOn: $configStore.config.scrollWheelCyclesLayoutsWhileDragging)
                    .toggleStyle(.checkbox)
                Toggle("Restore pre-snap window size when dragging out without snapping", isOn: $configStore.config.restoreSizeWhenDraggingOutOfZone)
                    .toggleStyle(.checkbox)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Keyboard Shortcuts Tab

    private var shortcutsTab: some View {
        Form {
            Section("Global Window Shortcuts") {
                Toggle("Enable Global Keyboard Shortcuts", isOn: $configStore.config.enableGlobalHotkeys)

                Picker("Modifier Chord:", selection: $configStore.config.hotkeyChord) {
                    ForEach(HotkeyChordChoice.allCases, id: \.self) { chord in
                        Text(chord.title).tag(chord)
                    }
                }
                .disabled(!configStore.config.enableGlobalHotkeys)
            }

            Section("Active Shortcut Reference") {
                let p = configStore.config.hotkeyChord.symbolPrefix
                shortcutRow(keys: "\(p) 1 … 9", action: "Snap focused window directly into Zone 1–9")
                shortcutRow(keys: "\(p) → / ←", action: "Move focused window to Next / Previous zone")
                shortcutRow(keys: "\(p) ↑", action: "Maximize focused window to usable screen")
                shortcutRow(keys: "\(p) ↓", action: "Restore window's pre-snap size & position")
                shortcutRow(keys: "\(p) Tab", action: "Move focused window to next connected display")
                shortcutRow(keys: "\(p) `", action: "Open ZoneLatch Visual Layout Editor")
                shortcutRow(keys: "\(p) \\", action: "Cycle active layout on current display")
            }
        }
        .formStyle(.grouped)
    }

    private func shortcutRow(keys: String, action: String) -> some View {
        HStack {
            Text(keys)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.08)))
            Spacer()
            Text(action)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Appearance & System Tab

    private var appearanceAndAppsTab: some View {
        Form {
            Section("Overlay Appearance") {
                Picker("Accent Theme:", selection: $configStore.config.overlayColor) {
                    ForEach(OverlayThemeColor.allCases, id: \.self) { theme in
                        Text(theme.title).tag(theme)
                    }
                }

                HStack {
                    Text("Overlay Opacity:")
                    Slider(value: $configStore.config.overlayOpacity, in: 0.35...1.0)
                    Text("\(Int((configStore.config.overlayOpacity * 100).rounded()))%")
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 40, alignment: .trailing)
                }

                Toggle("Show target pixel dimensions inside hovered zone", isOn: $configStore.config.showZoneDimensionsOnHover)
                    .toggleStyle(.checkbox)
            }

            Section("System, Permissions & Updates") {
                Toggle("Launch ZoneLatch at Login", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { enabled in
                        launchAtLogin.setEnabled(enabled)
                        configStore.config.launchAtLogin = enabled
                    }
                ))
                .toggleStyle(.checkbox)

                HStack {
                    let trusted = accessibility.isAccessibilityTrusted || forceTrustedDisplay
                    Label(
                        trusted ? "Accessibility Granted" : "Accessibility Not Granted",
                        systemImage: trusted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(trusted ? .green : .orange)

                    Spacer()

                    if !trusted {
                        Button("Grant Access…") {
                            accessibility.promptForAccessibilityAccess()
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ZoneLatch v\(UpdateChecker.currentAppVersion())")
                            .font(.system(size: 12.5, weight: .medium))
                        if let status = updateManager.updateCheckStatus {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(updateManager.availableUpdate != nil ? .blue : .secondary)
                        } else {
                            Text("Checks GitHub Releases automatically")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if let update = updateManager.availableUpdate {
                        Button("Notes") {
                            ReleaseNotesWindowController.shared.present(mode: .updateAvailable(update))
                        }
                        .controlSize(.small)
                        .disabled(updateManager.updateInstallProgress.isBusy)

                        if update.canInstallInApp {
                            Button(updateManager.updateInstallProgress.isBusy ? "Installing…" : "Install v\(update.version)") {
                                updateManager.installAvailableUpdate()
                            }
                            .controlSize(.small)
                            .buttonStyle(.borderedProminent)
                            .disabled(updateManager.updateInstallProgress.isBusy)
                        }
                    } else if let current = UpdateChecker.currentVersionChangelog() {
                        Button("What's New") {
                            ReleaseNotesWindowController.shared.present(mode: .whatsNew(version: current.version, notes: current.notes))
                        }
                        .controlSize(.small)
                    } else if forceTrustedDisplay {
                        Button("What's New") {}
                            .controlSize(.small)
                    }

                    Button(updateManager.isCheckingForUpdates ? "Checking…" : "Check Now") {
                        Task { await updateManager.checkForUpdates(manual: true) }
                    }
                    .controlSize(.small)
                    .disabled(updateManager.isCheckingForUpdates || updateManager.updateInstallProgress.isBusy)

                    Menu("Tools") {
                        Button("Open config.json") {
                            NSWorkspace.shared.activateFileViewerSelecting([configStore.configURL])
                        }
                        Button("Reload Config") {
                            configStore.reload()
                        }
                        Button("Open Log") {
                            NSWorkspace.shared.activateFileViewerSelecting([ZoneLogger.shared.logFileURL])
                        }
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)
                    .fixedSize()
                }
            }

            Section("Excluded App Bundle IDs") {
                HStack(spacing: 6) {
                    TextField("e.g. com.apple.QuickTimePlayerX", text: $newExcludedBundleID)
                        .textFieldStyle(.roundedBorder)
                    Button("Add") {
                        let trimmed = newExcludedBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, !configStore.config.excludedBundleIDs.contains(trimmed) else { return }
                        configStore.config.excludedBundleIDs.append(trimmed)
                        newExcludedBundleID = ""
                    }
                    .disabled(newExcludedBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                ForEach(configStore.config.excludedBundleIDs, id: \.self) { bundleID in
                    HStack {
                        Text(bundleID)
                            .font(.system(size: 11.5, design: .monospaced))
                        Spacer()
                        Button(role: .destructive) {
                            configStore.config.excludedBundleIDs.removeAll { $0 == bundleID }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

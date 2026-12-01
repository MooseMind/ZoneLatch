import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var configStore: ConfigStore
    @ObservedObject var accessibility: AccessibilityService
    @ObservedObject var updateManager: UpdateManager = .shared

    let onOpenEditor: (ZoneLayout?) -> Void
    let onOpenSettings: () -> Void
    let onOpenUpdate: ((AppReleaseInfo) -> Void)?
    let onDismissPopover: () -> Void
    private let overrideDisplays: [DisplayDescriptor]?
    private let forceTrustedDisplay: Bool

    @State private var displays: [DisplayDescriptor]
    @State private var selectedDisplayID: String = ""
    @State private var newSceneName: String = ""
    @State private var isCreatingScene: Bool = false

    public init(
        configStore: ConfigStore = .shared,
        accessibility: AccessibilityService = .shared,
        overrideDisplays: [DisplayDescriptor]? = nil,
        forceTrustedDisplay: Bool = false,
        onOpenEditor: @escaping (ZoneLayout?) -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenUpdate: ((AppReleaseInfo) -> Void)? = nil,
        onDismissPopover: @escaping () -> Void
    ) {
        self.configStore = configStore
        self.accessibility = accessibility
        self.overrideDisplays = overrideDisplays
        self.forceTrustedDisplay = forceTrustedDisplay
        self.onOpenEditor = onOpenEditor
        self.onOpenSettings = onOpenSettings
        self.onOpenUpdate = onOpenUpdate
        self.onDismissPopover = onDismissPopover
        let initial = overrideDisplays ?? ScreenGeometry.currentDisplays()
        self._displays = State(initialValue: initial)
        self._selectedDisplayID = State(initialValue: initial.first?.id ?? "")
    }

    private var activeDisplay: DisplayDescriptor? {
        displays.first(where: { $0.id == selectedDisplayID }) ?? displays.first
    }

    private var activeLayout: ZoneLayout {
        guard let disp = activeDisplay else {
            return configStore.config.allLayouts.first ?? ZoneLayout.builtInTemplates[0]
        }
        return configStore.config.activeLayout(for: disp)
    }

    private var themeSwiftUIColor: Color {
        Color(nsColor: configStore.config.overlayColor.nsColor)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar

            if !accessibility.isAccessibilityTrusted && !forceTrustedDisplay {
                accessibilityBanner
            }

            if displays.count > 1 {
                displayPicker
            }

            layoutGridSection

            Divider()

            quickSnapSection

            Divider()

            scenesSection

            Divider()

            footerBar
        }
        .padding(14)
        .frame(width: 380)
        .onAppear {
            guard overrideDisplays == nil else { return }
            _ = accessibility.refreshTrustStatus()
            displays = ScreenGeometry.currentDisplays()
            if selectedDisplayID.isEmpty || !displays.contains(where: { $0.id == selectedDisplayID }) {
                selectedDisplayID = displays.first?.id ?? ""
            }
            Task { await updateManager.checkForUpdates(manual: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            guard overrideDisplays == nil else { return }
            displays = ScreenGeometry.currentDisplays()
            if !displays.contains(where: { $0.id == selectedDisplayID }) {
                selectedDisplayID = displays.first?.id ?? ""
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.split.3x1.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(themeSwiftUIColor)

            VStack(alignment: .leading, spacing: 1) {
                Text("ZoneLatch")
                    .font(.system(size: 14, weight: .bold))
                Text("\(configStore.config.dragModifier.shortSymbol) + Drag to Snap  •  \(configStore.config.spanModifier.shortSymbol) to Span")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let update = updateManager.availableUpdate {
                Button {
                    onDismissPopover()
                    if let onOpenUpdate {
                        onOpenUpdate(update)
                    } else {
                        ReleaseNotesWindowController.shared.present(mode: .updateAvailable(update))
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10))
                        Text("v\(update.version)")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.blue.opacity(0.16)))
                    .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)
                .help("ZoneLatch v\(update.version) is available — click to view release notes and install")
            }

            Button {
                ZoneOverlayController.shared.previewActiveLayouts(
                    config: configStore.config,
                    focusDisplayID: activeDisplay?.id
                )
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Preview active zones on screen")

            Toggle("", isOn: $configStore.config.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(.orange)
                Text("Accessibility Permission Required")
                    .font(.system(size: 12, weight: .semibold))
            }
            Text("ZoneLatch needs macOS Accessibility access to detect window drags and snap windows into zones.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("Grant Accessibility Access…") {
                accessibility.promptForAccessibilityAccess()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    private var displayPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DISPLAY")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Picker("Display", selection: $selectedDisplayID) {
                ForEach(displays) { disp in
                    Text("\(disp.name) (\(disp.resolutionSummary))").tag(disp.id)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var layoutGridSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(displays.count > 1 ? "ACTIVE LAYOUT" : "LAYOUTS (\(activeDisplay?.name ?? "Display"))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    onDismissPopover()
                    onOpenEditor(activeLayout)
                } label: {
                    Label("Customize", systemImage: "slider.horizontal.below.rectangle")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(themeSwiftUIColor)
            }

            ScrollView(.vertical, showsIndicators: false) {
                let orderedLayouts = configStore.config.customLayouts + configStore.config.allLayouts.filter(\.isBuiltIn)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(orderedLayouts) { layout in
                        let selected = (layout.id == activeLayout.id)
                        Button {
                            if let disp = activeDisplay {
                                configStore.config.setActiveLayout(layout.id, for: disp)
                                ZoneOverlayController.shared.previewActiveLayouts(
                                    config: configStore.config,
                                    focusDisplayID: disp.id
                                )
                            } else {
                                configStore.config.setActiveLayout(layout.id, forDisplayID: nil)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                LayoutMiniThumbnail(
                                    layout: layout,
                                    isSelected: selected,
                                    accentColor: themeSwiftUIColor,
                                    aspectRatio: activeDisplay?.aspectRatio ?? 1.6
                                )
                                .frame(height: 56)

                                HStack(spacing: 4) {
                                    Text(layout.name)
                                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("\(layout.zones.count)")
                                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                                }
                            }
                            .padding(7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? themeSwiftUIColor.opacity(0.12) : Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? themeSwiftUIColor : Color.primary.opacity(0.10), lineWidth: selected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 290)
        }
    }

    private var quickSnapSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SNAP FOCUSED WINDOW")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if configStore.config.enableGlobalHotkeys {
                    Text("\(configStore.config.hotkeyChord.symbolPrefix)1–\(min(9, activeLayout.zones.count))")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 4) {
                ForEach(activeLayout.zones.prefix(9)) { zone in
                    Button {
                        onDismissPopover()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            ZoneLatchCoordinator.shared.snapFocusedWindow(toZoneNumber: zone.number)
                        }
                    } label: {
                        Text("\(zone.number)")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Snap focused window to \(zone.displayTitle)")
                }

                Button {
                    onDismissPopover()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        ZoneLatchCoordinator.shared.maximizeFocusedWindow()
                    }
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11))
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Maximize focused window (\(configStore.config.hotkeyChord.symbolPrefix)↑)")

                Button {
                    onDismissPopover()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        ZoneLatchCoordinator.shared.restoreOrCenterFocusedWindow()
                    }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11))
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Restore original pre-snap window size (\(configStore.config.hotkeyChord.symbolPrefix)↓)")
            }
        }
    }

    private var scenesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("WORKSPACE SCENES")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    isCreatingScene.toggle()
                    if isCreatingScene && newSceneName.isEmpty {
                        newSceneName = "Scene \(configStore.config.scenes.count + 1)"
                    }
                } label: {
                    Label("Snapshot", systemImage: "camera.viewfinder")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(themeSwiftUIColor)
            }

            if isCreatingScene {
                HStack(spacing: 6) {
                    TextField("Scene name", text: $newSceneName)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Button("Save") {
                        let trimmed = newSceneName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let scene = accessibility.captureWorkspaceScene(
                            name: trimmed,
                            displays: ScreenGeometry.currentDisplays(),
                            excludedBundleIDs: Set(configStore.config.excludedBundleIDs)
                        )
                        configStore.config.scenes.insert(scene, at: 0)
                        newSceneName = ""
                        isCreatingScene = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            if configStore.config.scenes.isEmpty {
                Text("Save a snapshot of your arranged app windows to restore anytime.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(configStore.config.scenes.prefix(3)) { scene in
                    HStack(spacing: 6) {
                        Image(systemName: "macwindow.on.rectangle")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text(scene.name)
                            .font(.system(size: 11.5, weight: .medium))
                            .lineLimit(1)
                        Text("(\(scene.entries.count))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Restore") {
                            onDismissPopover()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                                accessibility.restoreWorkspaceScene(
                                    scene,
                                    displays: ScreenGeometry.currentDisplays(),
                                    launchMissingApps: true
                                )
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button {
                            configStore.config.scenes.removeAll { $0.id == scene.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                onDismissPopover()
                onOpenEditor(activeLayout)
            } label: {
                Label("Layout Editor…", systemImage: "square.grid.3x1.below.line.grid.1x2")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                onDismissPopover()
                onOpenSettings()
            } label: {
                Label("Settings…", systemImage: "gearshape")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
        }
    }
}

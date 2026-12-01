import AppKit
import SwiftUI

public final class LayoutEditorWindowController: NSWindowController {
    public static let shared = LayoutEditorWindowController()

    private let viewModel = LayoutEditorViewModel()

    private init() {
        let rootView = LayoutEditorView(viewModel: viewModel)
        let hosting = NSHostingController(rootView: rootView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "ZoneLatch Layout Editor"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.setContentSize(NSSize(width: 1040, height: 640))
        win.minSize = NSSize(width: 880, height: 520)
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func present(initialLayout: ZoneLayout? = nil) {
        viewModel.refreshDisplays()
        if let initialLayout {
            viewModel.selectLayout(id: initialLayout.id)
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

public enum EditorTool: String, CaseIterable, Identifiable {
    case selectAndResize
    case splitVertical
    case splitHorizontal

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .selectAndResize: return "Select / Seams"
        case .splitVertical:   return "Split Vertical"
        case .splitHorizontal: return "Split Horizontal"
        }
    }

    public var icon: String {
        switch self {
        case .selectAndResize: return "cursorarrow.and.square.on.square.dashed"
        case .splitVertical:   return "square.split.2x1"
        case .splitHorizontal: return "square.split.1x2"
        }
    }
}

public final class LayoutEditorViewModel: ObservableObject {
    @Published public var displays: [DisplayDescriptor] = ScreenGeometry.currentDisplays()
    @Published public var selectedDisplayID: String = ""
    @Published public var selectedLayoutID: UUID = ZoneLayout.priorityGridID
    @Published public var selectedZoneIDs: Set<UUID> = []
    @Published public var activeTool: EditorTool = .selectAndResize

    public let configStore: ConfigStore

    public init(configStore: ConfigStore = .shared) {
        self.configStore = configStore
        refreshDisplays()
        if let disp = displays.first {
            selectedLayoutID = configStore.config.activeLayout(for: disp).id
        }
    }

    public var currentDisplay: DisplayDescriptor? {
        displays.first(where: { $0.id == selectedDisplayID }) ?? displays.first
    }

    public var currentLayout: ZoneLayout {
        configStore.config.allLayouts.first(where: { $0.id == selectedLayoutID })
            ?? configStore.config.allLayouts.first
            ?? ZoneLayout.builtInTemplates[0]
    }

    public func refreshDisplays() {
        displays = ScreenGeometry.currentDisplays()
        if selectedDisplayID.isEmpty || !displays.contains(where: { $0.id == selectedDisplayID }) {
            selectedDisplayID = displays.first?.id ?? ""
        }
    }

    public func selectLayout(id: UUID) {
        selectedLayoutID = id
        selectedZoneIDs.removeAll()
        if currentLayout.kind == .canvas {
            activeTool = .selectAndResize
        }
    }

    public func updateCurrentLayout(_ updated: ZoneLayout) {
        configStore.config.upsertLayout(updated)
    }

    public func activateOnSelectedDisplay(preview: Bool = true) {
        if let disp = currentDisplay {
            configStore.config.setActiveLayout(currentLayout.id, for: disp)
            if preview {
                ZoneOverlayController.shared.previewActiveLayouts(config: configStore.config, focusDisplayID: disp.id)
            }
        } else {
            configStore.config.setActiveLayout(currentLayout.id, forDisplayID: nil)
        }
    }

    public func createNewLayout(kind: LayoutKind) {
        let count = configStore.config.customLayouts.count + 1
        let zones: [ZoneDefinition]
        if kind == .grid {
            zones = [
                ZoneDefinition(number: 1, name: "Left", rect: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1.0)),
                ZoneDefinition(number: 2, name: "Right", rect: NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1.0))
            ]
        } else {
            zones = [
                ZoneDefinition(number: 1, name: "Workspace 1", rect: NormalizedRect(x: 0.04, y: 0.06, width: 0.56, height: 0.88)),
                ZoneDefinition(number: 2, name: "Workspace 2", rect: NormalizedRect(x: 0.44, y: 0.06, width: 0.52, height: 0.88))
            ]
        }
        let created = ZoneLayout(
            name: "Custom \(kind.title) \(count)",
            subtitle: "Custom \(kind.title) Layout",
            kind: kind,
            isBuiltIn: false,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: zones
        )
        configStore.config.upsertLayout(created)
        selectLayout(id: created.id)
    }

    public func duplicateCurrentLayout() {
        let dup = currentLayout.duplicatedAsCustom()
        configStore.config.upsertLayout(dup)
        selectLayout(id: dup.id)
    }

    public func resetBuiltInOverride() {
        guard currentLayout.isBuiltIn else { return }
        configStore.config.builtInOverrides.removeValue(forKey: currentLayout.id)
        selectedZoneIDs.removeAll()
    }

    public func deleteCurrentCustomLayout() {
        guard !currentLayout.isBuiltIn else { return }
        let idToRemove = currentLayout.id
        configStore.config.deleteCustomLayout(id: idToRemove)
        selectLayout(id: configStore.config.defaultLayoutID)
    }
}

private struct InternalGridSeam: Identifiable, Hashable {
    let index: Int
    let axis: SplitAxis
    let position: Double // Normalized X for vertical seam, Normalized Y for horizontal seam
    let rangeStart: Double
    let rangeEnd: Double

    var id: String {
        "\(axis.rawValue)-\(index)"
    }
}

public struct LayoutEditorView: View {
    @ObservedObject var viewModel: LayoutEditorViewModel
    @ObservedObject private var configStore: ConfigStore

    @State private var seamDragOrigin: Double?
    @State private var canvasDragInitialRect: NormalizedRect?
    @State private var canvasResizeInitialRect: NormalizedRect?

    public init(viewModel: LayoutEditorViewModel) {
        self.viewModel = viewModel
        self._configStore = ObservedObject(wrappedValue: viewModel.configStore)
    }

    private var layout: ZoneLayout {
        viewModel.currentLayout
    }

    private var accentColor: Color {
        Color(nsColor: configStore.config.overlayColor.nsColor)
    }

    private var isActiveOnSelectedDisplay: Bool {
        guard let disp = viewModel.currentDisplay else { return false }
        return configStore.config.activeLayout(for: disp).id == layout.id
    }

    public var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 235, idealWidth: 255, maxWidth: 290)

            VStack(spacing: 0) {
                editorTopToolbar
                Divider()
                interactiveStage
                Divider()
                editorBottomInspector
            }
            .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            viewModel.refreshDisplays()
        }
    }

    // MARK: - Left Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !viewModel.displays.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TARGET DISPLAY")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("Target Display", selection: $viewModel.selectedDisplayID) {
                        ForEach(viewModel.displays) { disp in
                            Text("\(disp.name) (\(disp.resolutionSummary))").tag(disp.id)
                        }
                    }
                    .labelsHidden()
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
            }

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("BUILT-IN TEMPLATES")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.top, 4)

                    ForEach(configStore.config.allLayouts.filter(\.isBuiltIn)) { item in
                        sidebarItemButton(for: item)
                    }

                    Text("CUSTOM LAYOUTS")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.top, 10)

                    if configStore.config.customLayouts.isEmpty {
                        Text("Click + Grid or + Canvas below to create a custom layout.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(configStore.config.customLayouts) { item in
                            sidebarItemButton(for: item)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }

            Divider()

            HStack(spacing: 6) {
                Button {
                    viewModel.createNewLayout(kind: .grid)
                } label: {
                    Label("+ Grid", systemImage: "rectangle.split.3x1")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    viewModel.createNewLayout(kind: .canvas)
                } label: {
                    Label("+ Canvas", systemImage: "uiwindow.split.2x1")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    viewModel.duplicateCurrentLayout()
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Duplicate selected layout")
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func sidebarItemButton(for item: ZoneLayout) -> some View {
        let isEditing = (item.id == viewModel.selectedLayoutID)
        return Button {
            viewModel.selectLayout(id: item.id)
        } label: {
            sidebarRow(for: item)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isEditing ? accentColor.opacity(0.14) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isEditing ? accentColor.opacity(0.55) : Color.clear, lineWidth: 1.2)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sidebarRow(for item: ZoneLayout) -> some View {
        let activeHere = (viewModel.currentDisplay.map { configStore.config.activeLayout(for: $0).id == item.id } ?? false)
        return HStack(spacing: 8) {
            LayoutMiniThumbnail(
                layout: item,
                isSelected: activeHere,
                accentColor: accentColor,
                aspectRatio: 1.6
            )
            .frame(width: 48, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(item.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    if activeHere {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 6, height: 6)
                    }
                }
                Text("\(item.kind.title) • \(item.zones.count) zones")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Top Toolbar

    private var editorTopToolbar: some View {
        HStack(spacing: 12) {
            TextField("Layout Name", text: Binding(
                get: { layout.name },
                set: { newName in
                    var copy = layout
                    copy.name = newName
                    viewModel.updateCurrentLayout(copy)
                }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 130, idealWidth: 165, maxWidth: 185)
            .disabled(layout.isBuiltIn)

            Text(layout.kind.title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(accentColor.opacity(0.15)))
                .foregroundStyle(accentColor)
                .fixedSize()

            if layout.kind == .grid {
                Picker("Tool", selection: $viewModel.activeTool) {
                    ForEach(EditorTool.allCases) { tool in
                        Label(tool.title, systemImage: tool.icon).tag(tool)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 330)

                if viewModel.selectedZoneIDs.count >= 2 {
                    Button {
                        if let merged = layout.mergingZones(ids: viewModel.selectedZoneIDs) {
                            viewModel.updateCurrentLayout(merged)
                            viewModel.selectedZoneIDs.removeAll()
                        }
                    } label: {
                        Label("Merge (\(viewModel.selectedZoneIDs.count))", systemImage: "arrow.triangle.merge")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            } else {
                Button {
                    var copy = layout
                    let n = copy.zones.count + 1
                    let offset = Double((n - 1) % 5) * 0.04
                    copy.zones.append(
                        ZoneDefinition(
                            number: n,
                            name: "Zone \(n)",
                            rect: NormalizedRect(x: 0.18 + offset, y: 0.14 + offset, width: 0.45, height: 0.60).clamped()
                        )
                    )
                    viewModel.updateCurrentLayout(copy)
                } label: {
                    Label("Add Floating Zone", systemImage: "plus.rectangle.on.rectangle")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Spacer()

            Button {
                viewModel.activateOnSelectedDisplay(preview: true)
            } label: {
                Label(
                    isActiveOnSelectedDisplay ? "Preview on Display" : "Apply to Display",
                    systemImage: isActiveOnSelectedDisplay ? "eye.fill" : "checkmark.circle.fill"
                )
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Interactive Proportional Stage

    private var interactiveStage: some View {
        GeometryReader { outerGeo in
            let availW = max(200, outerGeo.size.width - 48)
            let availH = max(160, outerGeo.size.height - 48)
            let aspect = viewModel.currentDisplay?.aspectRatio ?? (16.0 / 10.0)

            let stageSize: CGSize = {
                if availW / availH > aspect {
                    let h = availH
                    return CGSize(width: h * aspect, height: h)
                } else {
                    let w = availW
                    return CGSize(width: w, height: w / aspect)
                }
            }()

            VStack(spacing: 8) {
                Spacer(minLength: 0)

                ZStack(alignment: .topLeading) {
                    // Simulated Desktop Wallpaper Frame
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(nsColor: .underPageBackgroundColor),
                                    Color(nsColor: .windowBackgroundColor)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1.5)
                        )
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.selectedZoneIDs.removeAll()
                        }

                    let scaleFactor = stageSize.width / max(800, viewModel.currentDisplay?.frameAppKit.width ?? 1440)
                    let scaledMargin = CGFloat(layout.outerMargin) * scaleFactor * 1.8
                    let scaledGap = CGFloat(layout.zoneSpacing) * scaleFactor * 1.8
                    let innerW = max(80, stageSize.width - scaledMargin * 2)
                    let innerH = max(60, stageSize.height - scaledMargin * 2)

                    // Render Zones
                    ForEach(layout.zones) { zone in
                        zoneInteractiveCard(
                            zone: zone,
                            innerOrigin: CGPoint(x: scaledMargin, y: scaledMargin),
                            innerSize: CGSize(width: innerW, height: innerH),
                            gap: scaledGap
                        )
                    }

                    // Render Draggable Internal Seams in Grid Select/Seams Mode
                    if layout.kind == .grid && viewModel.activeTool == .selectAndResize {
                        ForEach(extractInternalSeams(from: layout)) { seam in
                            seamHandleView(
                                seam: seam,
                                innerOrigin: CGPoint(x: scaledMargin, y: scaledMargin),
                                innerSize: CGSize(width: innerW, height: innerH)
                            )
                        }
                    }
                }
                .coordinateSpace(name: "EditorStage")
                .frame(width: stageSize.width, height: stageSize.height)

                stageHintCaption

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.35))
    }

    private var stageHintCaption: some View {
        Group {
            if layout.kind == .grid {
                switch viewModel.activeTool {
                case .selectAndResize:
                    Text("Drag internal dividers to resize adjacent zones • Shift-click 2+ zones to Merge")
                case .splitVertical:
                    Text("Click inside any zone to split it into Left & Right columns (hold Shift to split Horizontally)")
                case .splitHorizontal:
                    Text("Click inside any zone to split it into Top & Bottom rows (hold Shift to split Vertically)")
                }
            } else {
                Text("Canvas Mode: Drag zones anywhere to move • Drag bottom-right corner handle to resize • Overlapping zones supported")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    private func zoneInteractiveCard(
        zone: ZoneDefinition,
        innerOrigin: CGPoint,
        innerSize: CGSize,
        gap: CGFloat
    ) -> some View {
        let halfGap = gap / 2
        let leftPad = zone.rect.minX > 0.002 ? halfGap : 0
        let rightPad = zone.rect.maxX < 0.998 ? halfGap : 0
        let topPad = zone.rect.minY > 0.002 ? halfGap : 0
        let bottomPad = zone.rect.maxY < 0.998 ? halfGap : 0

        let x = innerOrigin.x + CGFloat(zone.rect.minX) * innerSize.width + leftPad
        let y = innerOrigin.y + CGFloat(zone.rect.minY) * innerSize.height + topPad
        let w = max(24, CGFloat(zone.rect.width) * innerSize.width - leftPad - rightPad)
        let h = max(24, CGFloat(zone.rect.height) * innerSize.height - topPad - bottomPad)
        let isSelected = viewModel.selectedZoneIDs.contains(zone.id)

        return ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? accentColor.opacity(0.28) : accentColor.opacity(0.13))

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected ? accentColor : accentColor.opacity(0.55),
                        style: StrokeStyle(lineWidth: isSelected ? 2.2 : 1.4, dash: isSelected ? [] : [6, 4])
                    )

                VStack(spacing: 3) {
                    Text("\(zone.number)")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(accentColor.opacity(isSelected ? 0.95 : 0.78)))
                        .foregroundStyle(.white)

                    if !zone.name.isEmpty && w > 80 && h > 65 {
                        Text(zone.name)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }

                    if w > 90 && h > 80 {
                        Text("\(Int((zone.rect.width * 100).rounded()))% × \(Int((zone.rect.height * 100).rounded()))%")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                handleZoneClick(zone: zone)
            }
            .gesture(
                layout.kind == .canvas
                    ? DragGesture(minimumDistance: 3, coordinateSpace: .named("EditorStage"))
                        .onChanged { value in
                            if canvasDragInitialRect == nil {
                                canvasDragInitialRect = zone.rect
                                viewModel.selectedZoneIDs = [zone.id]
                            }
                            guard let base = canvasDragInitialRect else { return }
                            let dx = Double(value.translation.width / innerSize.width)
                            let dy = Double(value.translation.height / innerSize.height)
                            let snapStep = NSEvent.modifierFlags.contains(.option) ? 0.005 : 0.02
                            let nx = ((base.x + dx) / snapStep).rounded() * snapStep
                            let ny = ((base.y + dy) / snapStep).rounded() * snapStep
                            var updated = layout
                            if let idx = updated.zones.firstIndex(where: { $0.id == zone.id }) {
                                updated.zones[idx].rect = NormalizedRect(
                                    x: nx,
                                    y: ny,
                                    width: base.width,
                                    height: base.height
                                ).clamped(minSize: 0.08)
                                viewModel.updateCurrentLayout(updated)
                            }
                        }
                        .onEnded { _ in
                            canvasDragInitialRect = nil
                        }
                    : nil
            )

            // Canvas Bottom-Right Resize Handle
            if layout.kind == .canvas {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 9, weight: .bold))
                    .padding(5)
                    .background(Circle().fill(accentColor))
                    .foregroundStyle(.white)
                    .padding(5)
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .named("EditorStage"))
                            .onChanged { value in
                                if canvasResizeInitialRect == nil {
                                    canvasResizeInitialRect = zone.rect
                                    viewModel.selectedZoneIDs = [zone.id]
                                }
                                guard let base = canvasResizeInitialRect else { return }
                                let dw = Double(value.translation.width / innerSize.width)
                                let dh = Double(value.translation.height / innerSize.height)
                                let snapStep = NSEvent.modifierFlags.contains(.option) ? 0.005 : 0.02
                                let nw = ((base.width + dw) / snapStep).rounded() * snapStep
                                let nh = ((base.height + dh) / snapStep).rounded() * snapStep
                                var updated = layout
                                if let idx = updated.zones.firstIndex(where: { $0.id == zone.id }) {
                                    updated.zones[idx].rect = NormalizedRect(
                                        x: base.x,
                                        y: base.y,
                                        width: min(1.0 - base.x, max(0.08, nw)),
                                        height: min(1.0 - base.y, max(0.08, nh))
                                    ).clamped(minSize: 0.08)
                                    viewModel.updateCurrentLayout(updated)
                                }
                            }
                            .onEnded { _ in
                                canvasResizeInitialRect = nil
                            }
                    )
            }
        }
        .frame(width: w, height: h)
        .position(x: x + w / 2, y: y + h / 2)
    }

    private func handleZoneClick(zone: ZoneDefinition) {
        let shiftHeld = NSEvent.modifierFlags.contains(.shift)
        let cmdHeld = NSEvent.modifierFlags.contains(.command)

        if layout.kind == .grid && (viewModel.activeTool == .splitVertical || viewModel.activeTool == .splitHorizontal) {
            let baseAxis: SplitAxis = (viewModel.activeTool == .splitVertical) ? .vertical : .horizontal
            let effectiveAxis: SplitAxis = shiftHeld
                ? (baseAxis == .vertical ? .horizontal : .vertical)
                : baseAxis
            let split = layout.splittingZone(id: zone.id, axis: effectiveAxis, ratio: 0.5)
            viewModel.updateCurrentLayout(split)
            return
        }

        if shiftHeld || cmdHeld {
            if viewModel.selectedZoneIDs.contains(zone.id) {
                viewModel.selectedZoneIDs.remove(zone.id)
            } else {
                viewModel.selectedZoneIDs.insert(zone.id)
            }
        } else {
            viewModel.selectedZoneIDs = [zone.id]
        }
    }

    // MARK: - Internal Grid Seam Extraction & Dragging

    private func extractInternalSeams(from layout: ZoneLayout) -> [InternalGridSeam] {
        var seams: [InternalGridSeam] = []
        let eps = 0.012

        // Collect unique interior X boundaries
        var xPositions: [Double] = []
        for z in layout.zones {
            for candidate in [z.rect.minX, z.rect.maxX] where candidate > 0.03 && candidate < 0.97 {
                if !xPositions.contains(where: { abs($0 - candidate) <= eps }) {
                    xPositions.append(candidate)
                }
            }
        }
        xPositions.sort()
        var seamCounter = 0
        for xp in xPositions {
            let touching = layout.zones
                .filter { abs($0.rect.minX - xp) <= eps || abs($0.rect.maxX - xp) <= eps }
                .sorted { $0.rect.minY < $1.rect.minY }
            var segStart: Double?
            var segEnd: Double?
            for z in touching {
                if let s = segStart, let e = segEnd {
                    if z.rect.minY <= e + 0.02 {
                        segEnd = max(e, z.rect.maxY)
                    } else {
                        if e - s > 0.08 {
                            seams.append(InternalGridSeam(index: seamCounter, axis: .vertical, position: xp, rangeStart: s, rangeEnd: e))
                            seamCounter += 1
                        }
                        segStart = z.rect.minY
                        segEnd = z.rect.maxY
                    }
                } else {
                    segStart = z.rect.minY
                    segEnd = z.rect.maxY
                }
            }
            if let s = segStart, let e = segEnd, e - s > 0.08 {
                seams.append(InternalGridSeam(index: seamCounter, axis: .vertical, position: xp, rangeStart: s, rangeEnd: e))
                seamCounter += 1
            }
        }

        // Collect unique interior Y boundaries (grouped into contiguous X segments)
        var yPositions: [Double] = []
        for z in layout.zones {
            for candidate in [z.rect.minY, z.rect.maxY] where candidate > 0.03 && candidate < 0.97 {
                if !yPositions.contains(where: { abs($0 - candidate) <= eps }) {
                    yPositions.append(candidate)
                }
            }
        }
        yPositions.sort()
        for yp in yPositions {
            let touching = layout.zones
                .filter { abs($0.rect.minY - yp) <= eps || abs($0.rect.maxY - yp) <= eps }
                .sorted { $0.rect.minX < $1.rect.minX }
            var segStart: Double?
            var segEnd: Double?
            for z in touching {
                if let s = segStart, let e = segEnd {
                    if z.rect.minX <= e + 0.02 {
                        segEnd = max(e, z.rect.maxX)
                    } else {
                        if e - s > 0.08 {
                            seams.append(InternalGridSeam(index: seamCounter, axis: .horizontal, position: yp, rangeStart: s, rangeEnd: e))
                            seamCounter += 1
                        }
                        segStart = z.rect.minX
                        segEnd = z.rect.maxX
                    }
                } else {
                    segStart = z.rect.minX
                    segEnd = z.rect.maxX
                }
            }
            if let s = segStart, let e = segEnd, e - s > 0.08 {
                seams.append(InternalGridSeam(index: seamCounter, axis: .horizontal, position: yp, rangeStart: s, rangeEnd: e))
                seamCounter += 1
            }
        }

        return seams
    }

    private func seamHandleView(
        seam: InternalGridSeam,
        innerOrigin: CGPoint,
        innerSize: CGSize
    ) -> some View {
        let isVert = (seam.axis == .vertical)
        let cx = isVert
            ? innerOrigin.x + CGFloat(seam.position) * innerSize.width
            : innerOrigin.x + CGFloat((seam.rangeStart + seam.rangeEnd) / 2.0) * innerSize.width
        let cy = isVert
            ? innerOrigin.y + CGFloat((seam.rangeStart + seam.rangeEnd) / 2.0) * innerSize.height
            : innerOrigin.y + CGFloat(seam.position) * innerSize.height
        let w: CGFloat = isVert ? 16 : max(28, CGFloat(seam.rangeEnd - seam.rangeStart) * innerSize.width - 12)
        let h: CGFloat = isVert ? max(28, CGFloat(seam.rangeEnd - seam.rangeStart) * innerSize.height - 12) : 16

        return ZStack {
            Color.clear
            Capsule()
                .fill(Color.primary.opacity(0.32))
                .frame(width: isVert ? 4 : 28, height: isVert ? 28 : 4)
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                (isVert ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("EditorStage"))
                .onChanged { value in
                    if seamDragOrigin == nil {
                        seamDragOrigin = seam.position
                    }
                    guard let startPos = seamDragOrigin else { return }
                    let delta = isVert
                        ? Double(value.translation.width / innerSize.width)
                        : Double(value.translation.height / innerSize.height)
                    let snapStep = NSEvent.modifierFlags.contains(.option) ? 0.005 : 0.01
                    let snappedTarget = ((startPos + delta) / snapStep).rounded() * snapStep
                    let updated = layout.movingGridSeam(
                        axis: seam.axis,
                        from: seam.position,
                        to: snappedTarget
                    )
                    viewModel.updateCurrentLayout(updated)
                }
                .onEnded { _ in
                    seamDragOrigin = nil
                }
        )
        .position(x: cx, y: cy)
    }

    // MARK: - Bottom Inspector Bar

    private var editorBottomInspector: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Text("Outer Margin:")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { layout.outerMargin },
                        set: { val in
                            var copy = layout
                            copy.outerMargin = val.rounded()
                            viewModel.updateCurrentLayout(copy)
                        }
                    ),
                    in: 0...32
                )
                .frame(width: 95)
                Text("\(Int(layout.outerMargin)) pt")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 6) {
                Text("Zone Gap:")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { layout.zoneSpacing },
                        set: { val in
                            var copy = layout
                            copy.zoneSpacing = val.rounded()
                            viewModel.updateCurrentLayout(copy)
                        }
                    ),
                    in: 0...32
                )
                .frame(width: 95)
                Text("\(Int(layout.zoneSpacing)) pt")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 34, alignment: .trailing)
            }

            if viewModel.selectedZoneIDs.count == 1,
               let selID = viewModel.selectedZoneIDs.first,
               let selZone = layout.zones.first(where: { $0.id == selID }) {
                Divider().frame(height: 18)

                HStack(spacing: 6) {
                    Text("Zone \(selZone.number):")
                        .font(.system(size: 11.5, weight: .semibold))
                    TextField("Optional Label", text: Binding(
                        get: { selZone.name },
                        set: { newLabel in
                            var copy = layout
                            if let idx = copy.zones.firstIndex(where: { $0.id == selID }) {
                                copy.zones[idx].name = newLabel
                                viewModel.updateCurrentLayout(copy)
                            }
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 115)

                    if layout.zones.count > 1 && layout.kind == .canvas {
                        Button(role: .destructive) {
                            var copy = layout
                            copy.zones.removeAll { $0.id == selID }
                            copy.renumberZonesInReadingOrder()
                            viewModel.selectedZoneIDs.removeAll()
                            viewModel.updateCurrentLayout(copy)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Delete selected zone")
                    }
                }
            }

            Spacer()

            if layout.isBuiltIn {
                if configStore.config.builtInOverrides[layout.id] != nil {
                    Button("Reset Default") {
                        viewModel.resetBuiltInOverride()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } else {
                Button("Delete Layout", role: .destructive) {
                    viewModel.deleteCurrentCustomLayout()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

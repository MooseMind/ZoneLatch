import AppKit
import Carbon
import Foundation

public enum DragModifierChoice: String, Codable, CaseIterable, Sendable {
    case shift
    case control
    case option
    case command
    case none // Activate zones on any window drag without holding a modifier

    public var title: String {
        switch self {
        case .shift: return "Shift (⇧) — FancyZones Default"
        case .control: return "Control (⌃)"
        case .option: return "Option (⌥)"
        case .command: return "Command (⌘)"
        case .none: return "None (Show Zones on Every Window Drag)"
        }
    }

    public var shortSymbol: String {
        switch self {
        case .shift: return "⇧"
        case .control: return "⌃"
        case .option: return "⌥"
        case .command: return "⌘"
        case .none: return "Drag"
        }
    }

    public func isSatisfied(by flags: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .shift: return flags.contains(.shift)
        case .control: return flags.contains(.control)
        case .option: return flags.contains(.option)
        case .command: return flags.contains(.command)
        case .none: return true
        }
    }
}

public enum SpanModifierChoice: String, Codable, CaseIterable, Sendable {
    case control
    case option
    case command
    case shift
    case disabled

    public var title: String {
        switch self {
        case .control: return "Control (⌃)"
        case .option: return "Option (⌥)"
        case .command: return "Command (⌘)"
        case .shift: return "Shift (⇧)"
        case .disabled: return "Disabled"
        }
    }

    public var shortSymbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .command: return "⌘"
        case .shift: return "⇧"
        case .disabled: return "Off"
        }
    }

    public func isSatisfied(by flags: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .control: return flags.contains(.control)
        case .option: return flags.contains(.option)
        case .command: return flags.contains(.command)
        case .shift: return flags.contains(.shift)
        case .disabled: return false
        }
    }
}

public enum HotkeyChordChoice: String, Codable, CaseIterable, Sendable {
    case ctrlOption      // ⌃⌥
    case ctrlOptionCmd   // ⌃⌥⌘
    case ctrlShift       // ⌃⇧

    public var title: String {
        switch self {
        case .ctrlOption: return "Control + Option (⌃⌥)"
        case .ctrlOptionCmd: return "Control + Option + Command (⌃⌥⌘)"
        case .ctrlShift: return "Control + Shift (⌃⇧)"
        }
    }

    public var symbolPrefix: String {
        switch self {
        case .ctrlOption: return "⌃⌥"
        case .ctrlOptionCmd: return "⌃⌥⌘"
        case .ctrlShift: return "⌃⇧"
        }
    }

    public var carbonModifiers: UInt32 {
        switch self {
        case .ctrlOption:
            return UInt32(controlKey | optionKey)
        case .ctrlOptionCmd:
            return UInt32(controlKey | optionKey | cmdKey)
        case .ctrlShift:
            return UInt32(controlKey | shiftKey)
        }
    }
}

public enum OverlayThemeColor: String, Codable, CaseIterable, Sendable {
    case oceanBlue
    case indigo
    case emerald
    case amber
    case rose
    case graphite

    public var title: String {
        switch self {
        case .oceanBlue: return "Electric Blue"
        case .indigo: return "Indigo"
        case .emerald: return "Emerald"
        case .amber: return "Amber"
        case .rose: return "Coral Rose"
        case .graphite: return "Graphite"
        }
    }

    public var nsColor: NSColor {
        switch self {
        case .oceanBlue: return NSColor(calibratedRed: 0.14, green: 0.56, blue: 0.98, alpha: 1.0)
        case .indigo:    return NSColor(calibratedRed: 0.39, green: 0.40, blue: 0.95, alpha: 1.0)
        case .emerald:   return NSColor(calibratedRed: 0.10, green: 0.74, blue: 0.52, alpha: 1.0)
        case .amber:     return NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.12, alpha: 1.0)
        case .rose:      return NSColor(calibratedRed: 0.94, green: 0.31, blue: 0.44, alpha: 1.0)
        case .graphite:  return NSColor(calibratedRed: 0.58, green: 0.63, blue: 0.70, alpha: 1.0)
        }
    }
}

public struct SceneWindowEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var windowTitleHint: String
    public var displayID: String
    public var normalizedRect: NormalizedRect
    public var outerMargin: Double
    public var zoneSpacing: Double

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        windowTitleHint: String,
        displayID: String,
        normalizedRect: NormalizedRect,
        outerMargin: Double,
        zoneSpacing: Double
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.windowTitleHint = windowTitleHint
        self.displayID = displayID
        self.normalizedRect = normalizedRect
        self.outerMargin = outerMargin
        self.zoneSpacing = zoneSpacing
    }
}

public struct WorkspaceScene: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var entries: [SceneWindowEntry]

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        entries: [SceneWindowEntry]
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.entries = entries
    }
}

public struct RememberedDisplay: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hardwareFingerprint: String
    public var name: String
    public var lastResolution: String
    public var lastSeenAt: Date
    public var layoutID: UUID

    public init(
        id: String,
        hardwareFingerprint: String,
        name: String,
        lastResolution: String,
        lastSeenAt: Date = Date(),
        layoutID: UUID
    ) {
        self.id = id
        self.hardwareFingerprint = hardwareFingerprint
        self.name = name
        self.lastResolution = lastResolution
        self.lastSeenAt = lastSeenAt
        self.layoutID = layoutID
    }
}

public struct ZoneLatchConfig: Codable, Equatable, Sendable {
    public var version: Int
    public var isEnabled: Bool
    public var dragModifier: DragModifierChoice
    public var spanModifier: SpanModifierChoice
    public var enableZoneBorderSpanning: Bool
    public var rightClickTogglesZonesWhileDragging: Bool
    public var scrollWheelCyclesLayoutsWhileDragging: Bool
    public var restoreSizeWhenDraggingOutOfZone: Bool
    public var enableGlobalHotkeys: Bool
    public var hotkeyChord: HotkeyChordChoice
    public var overlayColor: OverlayThemeColor
    public var overlayOpacity: Double
    public var showZoneDimensionsOnHover: Bool
    public var excludedBundleIDs: [String]
    public var customLayouts: [ZoneLayout]
    public var builtInOverrides: [UUID: ZoneLayout]
    public var displayLayouts: [String: UUID]
    public var rememberedDisplays: [String: RememberedDisplay]
    public var defaultLayoutID: UUID
    public var scenes: [WorkspaceScene]

    public init(
        version: Int = 1,
        isEnabled: Bool = true,
        dragModifier: DragModifierChoice = .shift,
        spanModifier: SpanModifierChoice = .control,
        enableZoneBorderSpanning: Bool = true,
        rightClickTogglesZonesWhileDragging: Bool = true,
        scrollWheelCyclesLayoutsWhileDragging: Bool = true,
        restoreSizeWhenDraggingOutOfZone: Bool = false,
        enableGlobalHotkeys: Bool = true,
        hotkeyChord: HotkeyChordChoice = .ctrlOption,
        overlayColor: OverlayThemeColor = .oceanBlue,
        overlayOpacity: Double = 0.90,
        showZoneDimensionsOnHover: Bool = true,
        excludedBundleIDs: [String] = [
            "com.apple.Spotlight",
            "com.apple.controlcenter",
            "com.apple.notificationcenterui"
        ],
        customLayouts: [ZoneLayout] = [],
        builtInOverrides: [UUID: ZoneLayout] = [:],
        displayLayouts: [String: UUID] = [:],
        rememberedDisplays: [String: RememberedDisplay] = [:],
        defaultLayoutID: UUID = ZoneLayout.priorityGridID,
        scenes: [WorkspaceScene] = []
    ) {
        self.version = version
        self.isEnabled = isEnabled
        self.dragModifier = dragModifier
        self.spanModifier = spanModifier
        self.enableZoneBorderSpanning = enableZoneBorderSpanning
        self.rightClickTogglesZonesWhileDragging = rightClickTogglesZonesWhileDragging
        self.scrollWheelCyclesLayoutsWhileDragging = scrollWheelCyclesLayoutsWhileDragging
        self.restoreSizeWhenDraggingOutOfZone = restoreSizeWhenDraggingOutOfZone
        self.enableGlobalHotkeys = enableGlobalHotkeys
        self.hotkeyChord = hotkeyChord
        self.overlayColor = overlayColor
        self.overlayOpacity = overlayOpacity
        self.showZoneDimensionsOnHover = showZoneDimensionsOnHover
        self.excludedBundleIDs = excludedBundleIDs
        self.customLayouts = customLayouts
        self.builtInOverrides = builtInOverrides
        self.displayLayouts = displayLayouts
        self.rememberedDisplays = rememberedDisplays
        self.defaultLayoutID = defaultLayoutID
        self.scenes = scenes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        dragModifier = try c.decodeIfPresent(DragModifierChoice.self, forKey: .dragModifier) ?? .shift
        spanModifier = try c.decodeIfPresent(SpanModifierChoice.self, forKey: .spanModifier) ?? .control
        enableZoneBorderSpanning = try c.decodeIfPresent(Bool.self, forKey: .enableZoneBorderSpanning) ?? true
        rightClickTogglesZonesWhileDragging = try c.decodeIfPresent(Bool.self, forKey: .rightClickTogglesZonesWhileDragging) ?? true
        scrollWheelCyclesLayoutsWhileDragging = try c.decodeIfPresent(Bool.self, forKey: .scrollWheelCyclesLayoutsWhileDragging) ?? true
        restoreSizeWhenDraggingOutOfZone = try c.decodeIfPresent(Bool.self, forKey: .restoreSizeWhenDraggingOutOfZone) ?? false
        enableGlobalHotkeys = try c.decodeIfPresent(Bool.self, forKey: .enableGlobalHotkeys) ?? true
        hotkeyChord = try c.decodeIfPresent(HotkeyChordChoice.self, forKey: .hotkeyChord) ?? .ctrlOption
        overlayColor = try c.decodeIfPresent(OverlayThemeColor.self, forKey: .overlayColor) ?? .oceanBlue
        overlayOpacity = try c.decodeIfPresent(Double.self, forKey: .overlayOpacity) ?? 0.90
        showZoneDimensionsOnHover = try c.decodeIfPresent(Bool.self, forKey: .showZoneDimensionsOnHover) ?? true
        excludedBundleIDs = try c.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? [
            "com.apple.Spotlight",
            "com.apple.controlcenter",
            "com.apple.notificationcenterui"
        ]
        customLayouts = try c.decodeIfPresent([ZoneLayout].self, forKey: .customLayouts) ?? []
        builtInOverrides = try c.decodeIfPresent([UUID: ZoneLayout].self, forKey: .builtInOverrides) ?? [:]
        displayLayouts = try c.decodeIfPresent([String: UUID].self, forKey: .displayLayouts) ?? [:]
        rememberedDisplays = try c.decodeIfPresent([String: RememberedDisplay].self, forKey: .rememberedDisplays) ?? [:]
        defaultLayoutID = try c.decodeIfPresent(UUID.self, forKey: .defaultLayoutID) ?? ZoneLayout.priorityGridID
        scenes = try c.decodeIfPresent([WorkspaceScene].self, forKey: .scenes) ?? []
    }

    public var allLayouts: [ZoneLayout] {
        let builtIns = ZoneLayout.builtInTemplates.map { builtInOverrides[$0.id] ?? $0 }
        return builtIns + customLayouts
    }

    /// Resolves the active layout for a connected `DisplayDescriptor`, matching first by CoreGraphics UUID
    /// and falling back to hardware EDID fingerprint (Vendor/Model/Serial/Name) so plugging the same monitor
    /// into a different USB-C / Thunderbolt port still restores its saved layout.
    public func activeLayout(for display: DisplayDescriptor) -> ZoneLayout {
        let layouts = allLayouts
        if let assignedID = displayLayouts[display.id] ?? rememberedDisplays[display.id]?.layoutID,
           let found = layouts.first(where: { $0.id == assignedID }) {
            return found
        }
        if let fingerprintMatch = rememberedDisplays.values
            .filter({ $0.hardwareFingerprint == display.hardwareFingerprint })
            .max(by: { $0.lastSeenAt < $1.lastSeenAt }),
           let found = layouts.first(where: { $0.id == fingerprintMatch.layoutID }) {
            return found
        }
        return activeLayout(forDisplayID: display.id)
    }

    public func activeLayout(forDisplayID displayID: String) -> ZoneLayout {
        let layouts = allLayouts
        if let assignedID = displayLayouts[displayID] ?? rememberedDisplays[displayID]?.layoutID,
           let found = layouts.first(where: { $0.id == assignedID }) {
            return found
        }
        if let fallback = layouts.first(where: { $0.id == defaultLayoutID }) {
            return fallback
        }
        return ZoneLayout.builtInTemplates[0]
    }

    public mutating func setActiveLayout(_ layoutID: UUID, for display: DisplayDescriptor) {
        displayLayouts[display.id] = layoutID
        rememberedDisplays[display.id] = RememberedDisplay(
            id: display.id,
            hardwareFingerprint: display.hardwareFingerprint,
            name: display.name,
            lastResolution: display.resolutionSummary,
            lastSeenAt: Date(),
            layoutID: layoutID
        )
        // Keep any other port-UUID entries for the exact same physical monitor synced too
        for (key, entry) in rememberedDisplays where entry.hardwareFingerprint == display.hardwareFingerprint && key != display.id {
            var updated = entry
            updated.layoutID = layoutID
            updated.lastSeenAt = Date()
            rememberedDisplays[key] = updated
            displayLayouts[key] = layoutID
        }
    }

    public mutating func setActiveLayout(_ layoutID: UUID, forDisplayID displayID: String?) {
        if let displayID {
            displayLayouts[displayID] = layoutID
            if var remembered = rememberedDisplays[displayID] {
                remembered.layoutID = layoutID
                remembered.lastSeenAt = Date()
                rememberedDisplays[displayID] = remembered
            }
        } else {
            defaultLayoutID = layoutID
        }
    }

    public mutating func syncConnectedDisplays(_ displays: [DisplayDescriptor]) {
        for disp in displays {
            let resolved = activeLayout(for: disp)
            displayLayouts[disp.id] = resolved.id
            rememberedDisplays[disp.id] = RememberedDisplay(
                id: disp.id,
                hardwareFingerprint: disp.hardwareFingerprint,
                name: disp.name,
                lastResolution: disp.resolutionSummary,
                lastSeenAt: Date(),
                layoutID: resolved.id
            )
        }
    }

    public mutating func forgetDisplay(id: String) {
        rememberedDisplays.removeValue(forKey: id)
        displayLayouts.removeValue(forKey: id)
    }

    public mutating func upsertLayout(_ layout: ZoneLayout) {
        if layout.isBuiltIn {
            builtInOverrides[layout.id] = layout
        } else if let idx = customLayouts.firstIndex(where: { $0.id == layout.id }) {
            customLayouts[idx] = layout
        } else {
            customLayouts.append(layout)
        }
    }

    public mutating func deleteCustomLayout(id: UUID) {
        customLayouts.removeAll { $0.id == id }
        for (disp, lid) in displayLayouts where lid == id {
            displayLayouts[disp] = defaultLayoutID
        }
        for (key, var entry) in rememberedDisplays where entry.layoutID == id {
            entry.layoutID = defaultLayoutID
            rememberedDisplays[key] = entry
        }
        if defaultLayoutID == id {
            defaultLayoutID = ZoneLayout.priorityGridID
        }
    }
}

public final class ConfigStore: ObservableObject {
    public static let shared = ConfigStore()

    @Published public var config: ZoneLatchConfig {
        didSet {
            if !isLoading {
                save()
            }
        }
    }

    public let configURL: URL
    private var isLoading = false

    public init(customURL: URL? = nil) {
        if let customURL {
            self.configURL = customURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("ZoneLatch", isDirectory: true)
            try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
            self.configURL = appSupport.appendingPathComponent("config.json")
        }
        self.isLoading = true
        self.config = Self.load(from: self.configURL)
        self.isLoading = false
    }

    public static func load(from url: URL) -> ZoneLatchConfig {
        guard let data = try? Data(contentsOf: url) else {
            return ZoneLatchConfig()
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(ZoneLatchConfig.self, from: data) {
            return decoded
        }
        ZoneLogger.shared.warn("Failed to decode config at \(url.path); falling back to defaults.")
        return ZoneLatchConfig()
    }

    public func reload() {
        isLoading = true
        config = Self.load(from: configURL)
        isLoading = false
    }

    public func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(
                at: configURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try encoder.encode(config)
            try data.write(to: configURL, options: .atomic)
        } catch {
            ZoneLogger.shared.error("Failed to save config: \(error.localizedDescription)")
        }
    }
}

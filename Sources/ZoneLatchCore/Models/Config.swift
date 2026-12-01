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

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        bundleIdentifier = (try? c.decodeIfPresent(String.self, forKey: .bundleIdentifier)) ?? ""
        appName = (try? c.decodeIfPresent(String.self, forKey: .appName)) ?? "App"
        windowTitleHint = (try? c.decodeIfPresent(String.self, forKey: .windowTitleHint)) ?? ""
        displayID = (try? c.decodeIfPresent(String.self, forKey: .displayID)) ?? ""
        normalizedRect = try c.decode(NormalizedRect.self, forKey: .normalizedRect)
        outerMargin = (try? c.decodeIfPresent(Double.self, forKey: .outerMargin)) ?? 0
        zoneSpacing = (try? c.decodeIfPresent(Double.self, forKey: .zoneSpacing)) ?? 0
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

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Scene"
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        entries = (try? c.decodeIfPresent([SceneWindowEntry].self, forKey: .entries)) ?? []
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

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        hardwareFingerprint = (try? c.decodeIfPresent(String.self, forKey: .hardwareFingerprint)) ?? id
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Display"
        lastResolution = (try? c.decodeIfPresent(String.self, forKey: .lastResolution)) ?? ""
        lastSeenAt = (try? c.decodeIfPresent(Date.self, forKey: .lastSeenAt)) ?? Date()
        layoutID = (try? c.decodeIfPresent(UUID.self, forKey: .layoutID)) ?? ZoneLayout.priorityGridID
    }
}

public struct ZoneLatchConfig: Codable, Equatable, Sendable {
    public var version: Int
    public var isEnabled: Bool
    public var launchAtLogin: Bool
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
        launchAtLogin: Bool = false,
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
        self.launchAtLogin = launchAtLogin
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

    private enum CodingKeys: String, CodingKey {
        case version
        case isEnabled
        case launchAtLogin
        case dragModifier
        case spanModifier
        case enableZoneBorderSpanning
        case rightClickTogglesZonesWhileDragging
        case scrollWheelCyclesLayoutsWhileDragging
        case restoreSizeWhenDraggingOutOfZone
        case enableGlobalHotkeys
        case hotkeyChord
        case overlayColor
        case overlayOpacity
        case showZoneDimensionsOnHover
        case excludedBundleIDs
        case customLayouts
        case builtInOverrides
        case displayLayouts
        case rememberedDisplays
        case defaultLayoutID
        case scenes
    }

    private static func decodeSafe<T: Decodable>(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys,
        default defaultValue: T
    ) -> T {
        (try? container.decodeIfPresent(T.self, forKey: key)) ?? defaultValue
    }

    private static func decodeBuiltInOverrides(
        from container: KeyedDecodingContainer<CodingKeys>
    ) -> [UUID: ZoneLayout] {
        guard container.contains(.builtInOverrides) else { return [:] }

        // Format A: Clean JSON object { "<uuid>": ZoneLayout }
        if let stringDict = try? container.decodeIfPresent([String: ZoneLayout].self, forKey: .builtInOverrides) {
            var mapped: [UUID: ZoneLayout] = [:]
            for (k, v) in stringDict {
                if let uuid = UUID(uuidString: k) {
                    mapped[uuid] = v
                }
            }
            return mapped
        }

        // Format B: Swift's legacy [UUID, ZoneLayout, ...] unkeyed array encoding
        if let legacyDict = try? container.decodeIfPresent([UUID: ZoneLayout].self, forKey: .builtInOverrides) {
            return legacyDict
        }

        return [:]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = Self.decodeSafe(c, forKey: .version, default: 1)
        isEnabled = Self.decodeSafe(c, forKey: .isEnabled, default: true)
        launchAtLogin = Self.decodeSafe(c, forKey: .launchAtLogin, default: false)
        dragModifier = Self.decodeSafe(c, forKey: .dragModifier, default: .shift)
        spanModifier = Self.decodeSafe(c, forKey: .spanModifier, default: .control)
        enableZoneBorderSpanning = Self.decodeSafe(c, forKey: .enableZoneBorderSpanning, default: true)
        rightClickTogglesZonesWhileDragging = Self.decodeSafe(c, forKey: .rightClickTogglesZonesWhileDragging, default: true)
        scrollWheelCyclesLayoutsWhileDragging = Self.decodeSafe(c, forKey: .scrollWheelCyclesLayoutsWhileDragging, default: true)
        restoreSizeWhenDraggingOutOfZone = Self.decodeSafe(c, forKey: .restoreSizeWhenDraggingOutOfZone, default: false)
        enableGlobalHotkeys = Self.decodeSafe(c, forKey: .enableGlobalHotkeys, default: true)
        hotkeyChord = Self.decodeSafe(c, forKey: .hotkeyChord, default: .ctrlOption)
        overlayColor = Self.decodeSafe(c, forKey: .overlayColor, default: .oceanBlue)
        overlayOpacity = Self.decodeSafe(c, forKey: .overlayOpacity, default: 0.90)
        showZoneDimensionsOnHover = Self.decodeSafe(c, forKey: .showZoneDimensionsOnHover, default: true)
        excludedBundleIDs = Self.decodeSafe(c, forKey: .excludedBundleIDs, default: [
            "com.apple.Spotlight",
            "com.apple.controlcenter",
            "com.apple.notificationcenterui"
        ])
        customLayouts = Self.decodeSafe(c, forKey: .customLayouts, default: [])
        builtInOverrides = Self.decodeBuiltInOverrides(from: c)
        displayLayouts = Self.decodeSafe(c, forKey: .displayLayouts, default: [:])
        rememberedDisplays = Self.decodeSafe(c, forKey: .rememberedDisplays, default: [:])
        defaultLayoutID = Self.decodeSafe(c, forKey: .defaultLayoutID, default: ZoneLayout.priorityGridID)
        scenes = Self.decodeSafe(c, forKey: .scenes, default: [])
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(isEnabled, forKey: .isEnabled)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(dragModifier, forKey: .dragModifier)
        try c.encode(spanModifier, forKey: .spanModifier)
        try c.encode(enableZoneBorderSpanning, forKey: .enableZoneBorderSpanning)
        try c.encode(rightClickTogglesZonesWhileDragging, forKey: .rightClickTogglesZonesWhileDragging)
        try c.encode(scrollWheelCyclesLayoutsWhileDragging, forKey: .scrollWheelCyclesLayoutsWhileDragging)
        try c.encode(restoreSizeWhenDraggingOutOfZone, forKey: .restoreSizeWhenDraggingOutOfZone)
        try c.encode(enableGlobalHotkeys, forKey: .enableGlobalHotkeys)
        try c.encode(hotkeyChord, forKey: .hotkeyChord)
        try c.encode(overlayColor, forKey: .overlayColor)
        try c.encode(overlayOpacity, forKey: .overlayOpacity)
        try c.encode(showZoneDimensionsOnHover, forKey: .showZoneDimensionsOnHover)
        try c.encode(excludedBundleIDs, forKey: .excludedBundleIDs)
        try c.encode(customLayouts, forKey: .customLayouts)
        let stringOverrides = Dictionary(uniqueKeysWithValues: builtInOverrides.map { ($0.key.uuidString, $0.value) })
        try c.encode(stringOverrides, forKey: .builtInOverrides)
        try c.encode(displayLayouts, forKey: .displayLayouts)
        try c.encode(rememberedDisplays, forKey: .rememberedDisplays)
        try c.encode(defaultLayoutID, forKey: .defaultLayoutID)
        try c.encode(scenes, forKey: .scenes)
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

    @discardableResult
    public mutating func syncConnectedDisplays(_ displays: [DisplayDescriptor]) -> Bool {
        var didChange = false
        for disp in displays {
            let resolved = activeLayout(for: disp)
            if displayLayouts[disp.id] != resolved.id {
                displayLayouts[disp.id] = resolved.id
                didChange = true
            }
            let existing = rememberedDisplays[disp.id]
            if existing == nil ||
               existing?.hardwareFingerprint != disp.hardwareFingerprint ||
               existing?.name != disp.name ||
               existing?.lastResolution != disp.resolutionSummary ||
               existing?.layoutID != resolved.id {
                rememberedDisplays[disp.id] = RememberedDisplay(
                    id: disp.id,
                    hardwareFingerprint: disp.hardwareFingerprint,
                    name: disp.name,
                    lastResolution: disp.resolutionSummary,
                    lastSeenAt: Date(),
                    layoutID: resolved.id
                )
                didChange = true
            }
        }
        return didChange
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
    public var backupURL: URL {
        configURL.deletingLastPathComponent().appendingPathComponent("config.backup.json")
    }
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
        let fm = FileManager.default
        let backupURL = url.deletingLastPathComponent().appendingPathComponent("config.backup.json")

        guard fm.fileExists(atPath: url.path) else {
            if let backupData = try? Data(contentsOf: backupURL),
               let recovered = decodeConfig(from: backupData) {
                ZoneLogger.shared.warn("Missing config at \(url.path); recovered from \(backupURL.lastPathComponent).")
                return recovered
            }
            return ZoneLatchConfig()
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(ZoneLatchConfig.self, from: data)
        } catch {
            ZoneLogger.shared.error("Failed to decode config at \(url.path): \(error)")

            // Preserve the unreadable file before ever recovering or falling back
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let stamp = formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let corruptURL = url.deletingLastPathComponent()
                .appendingPathComponent("config.corrupt-\(stamp).json")
            try? fm.copyItem(at: url, to: corruptURL)

            if let backupData = try? Data(contentsOf: backupURL),
               let recovered = decodeConfig(from: backupData) {
                ZoneLogger.shared.warn("Recovered config from backup \(backupURL.path) (corrupt copy saved to \(corruptURL.lastPathComponent)).")
                return recovered
            }
            return ZoneLatchConfig()
        }
    }

    private static func decodeConfig(from data: Data) -> ZoneLatchConfig? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ZoneLatchConfig.self, from: data)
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
        let fm = FileManager.default
        do {
            try fm.createDirectory(
                at: configURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            // Keep a rolling last-known-good backup before overwriting an existing valid config
            if fm.fileExists(atPath: configURL.path),
               let existingData = try? Data(contentsOf: configURL),
               !existingData.isEmpty,
               Self.decodeConfig(from: existingData) != nil {
                try? fm.removeItem(at: backupURL)
                try? fm.copyItem(at: configURL, to: backupURL)
            }
            let data = try encoder.encode(config)
            try data.write(to: configURL, options: .atomic)
        } catch {
            ZoneLogger.shared.error("Failed to save config: \(error.localizedDescription)")
        }
    }
}

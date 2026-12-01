import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public struct TrackedWindow {
    public let axWindow: AXUIElement
    public let axApp: AXUIElement
    public let pid: pid_t
    public let windowID: CGWindowID?
    public let windowKey: String
    public let bundleIdentifier: String
    public let appName: String
    public let title: String

    public init(
        axWindow: AXUIElement,
        axApp: AXUIElement,
        pid: pid_t,
        windowID: CGWindowID? = nil,
        windowKey: String,
        bundleIdentifier: String,
        appName: String,
        title: String
    ) {
        self.axWindow = axWindow
        self.axApp = axApp
        self.pid = pid
        self.windowID = windowID
        self.windowKey = windowKey
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
    }
}

/// Manages macOS Accessibility permissions, window discovery, reliable multi-display window snapping,
/// pre-snap frame history, and workspace scene snapshots.
public final class AccessibilityService: ObservableObject {
    public static let shared = AccessibilityService()

    @Published public private(set) var isAccessibilityTrusted: Bool

    private let trustProvider: () -> Bool
    private var trustPollTimer: Timer?
    private var preSnapFrames: [String: CGRect] = [:]
    private let messagingTimeoutSeconds: Float = 0.20

    public var isTrustPollingActive: Bool {
        trustPollTimer != nil
    }

    // Optional private SkyLight/AX symbol to get exact CGWindowID for an AXUIElement when available
    private typealias AXGetWindowFunc = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private lazy var axGetWindowID: AXGetWindowFunc? = {
        guard let handle = dlopen(nil, RTLD_LAZY),
              let sym = dlsym(handle, "_AXUIElementGetWindow") else {
            return nil
        }
        return unsafeBitCast(sym, to: AXGetWindowFunc.self)
    }()

    internal init(trustProvider: @escaping () -> Bool = { AXIsProcessTrusted() }) {
        self.trustProvider = trustProvider
        self.isAccessibilityTrusted = trustProvider()
        _ = refreshTrustStatus()
    }

    deinit {
        trustPollTimer?.invalidate()
    }

    // MARK: - Trust & Permissions

    @discardableResult
    public func refreshTrustStatus() -> Bool {
        let trusted = trustProvider()
        let applyUpdate = { [weak self] in
            guard let self else { return }
            if self.isAccessibilityTrusted != trusted {
                self.isAccessibilityTrusted = trusted
            }
            if trusted {
                self.stopTrustPolling()
            } else if self.trustPollTimer == nil {
                self.startTrustPolling()
            }
        }

        if Thread.isMainThread {
            applyUpdate()
        } else {
            DispatchQueue.main.async(execute: applyUpdate)
        }
        return trusted
    }

    public func promptForAccessibilityAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        if !refreshTrustStatus() {
            startTrustPolling()
        }
    }

    private func startTrustPolling() {
        let schedule = { [weak self] in
            guard let self, !self.isAccessibilityTrusted, self.trustPollTimer == nil else { return }
            self.trustPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                guard let self else { return }
                _ = self.refreshTrustStatus()
            }
        }
        if Thread.isMainThread {
            schedule()
        } else {
            DispatchQueue.main.async(execute: schedule)
        }
    }

    private func stopTrustPolling() {
        let invalidate = { [weak self] in
            self?.trustPollTimer?.invalidate()
            self?.trustPollTimer = nil
        }
        if Thread.isMainThread {
            invalidate()
        } else {
            DispatchQueue.main.async(execute: invalidate)
        }
    }

    // MARK: - Window Discovery

    /// Resolves the movable application window under `cgPoint` (Quartz top-left coordinates).
    public func windowAtPoint(
        cgPoint: CGPoint,
        excludedBundleIDs: Set<String>
    ) -> (window: TrackedWindow, frame: CGRect)? {
        guard AXIsProcessTrusted() else { return nil }
        let ownPID = ProcessInfo.processInfo.processIdentifier

        // Strategy 1: Direct Accessibility hit-testing
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeoutSeconds)
        var hitElement: AXUIElement?
        let hitErr = AXUIElementCopyElementAtPosition(
            systemWide,
            Float(cgPoint.x),
            Float(cgPoint.y),
            &hitElement
        )

        if hitErr == .success, let element = hitElement {
            var pid: pid_t = 0
            AXUIElementGetPid(element, &pid)
            if pid > 0 && pid != ownPID {
                if let axWin = ascendToWindow(from: element),
                   let tracked = makeTrackedWindow(axWindow: axWin, pid: pid, excludedBundleIDs: excludedBundleIDs),
                   isWindowMovable(axWin),
                   let rect = frame(of: axWin) {
                    return (tracked, rect)
                }
            }
        }

        // Strategy 2: Fallback via CoreGraphics on-screen window z-order list (handles Chromium/Electron custom titlebars)
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        for entry in infoList {
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let cgBounds = CGRect(dictionaryRepresentation: boundsDict),
                  cgBounds.width >= 80, cgBounds.height >= 60,
                  cgBounds.contains(cgPoint) else {
                continue
            }

            if let app = NSRunningApplication(processIdentifier: pid),
               let bundleID = app.bundleIdentifier,
               excludedBundleIDs.contains(bundleID) {
                continue
            }

            let targetWinNumber = entry[kCGWindowNumber as String] as? UInt32
            if let matched = matchAXWindow(forPID: pid, targetBounds: cgBounds, targetWindowID: targetWinNumber, excludedBundleIDs: excludedBundleIDs) {
                return matched
            }
        }

        // Strategy 3: Fallback to the frontmost focused window if cursor is within or on its border
        if let focused = focusedWindow(excludedBundleIDs: excludedBundleIDs),
           focused.frame.insetBy(dx: -8, dy: -8).contains(cgPoint) {
            return focused
        }

        return nil
    }

    /// Resolves the currently focused movable standard window (used for keyboard shortcuts).
    public func focusedWindow(excludedBundleIDs: Set<String>) -> (window: TrackedWindow, frame: CGRect)? {
        guard AXIsProcessTrusted() else { return nil }
        let ownPID = ProcessInfo.processInfo.processIdentifier

        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.processIdentifier != ownPID else {
            return nil
        }

        if let bundleID = frontApp.bundleIdentifier, excludedBundleIDs.contains(bundleID) {
            return nil
        }

        let pid = frontApp.processIdentifier
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, messagingTimeoutSeconds)

        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
           let focusedRef,
           CFGetTypeID(focusedRef) == AXUIElementGetTypeID() {
            let axWin = focusedRef as! AXUIElement
            if isWindowMovable(axWin),
               let tracked = makeTrackedWindow(axWindow: axWin, pid: pid, excludedBundleIDs: excludedBundleIDs),
               let rect = frame(of: axWin) {
                return (tracked, rect)
            }
        }

        var mainRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXMainWindowAttribute as CFString, &mainRef) == .success,
           let mainRef,
           CFGetTypeID(mainRef) == AXUIElementGetTypeID() {
            let axWin = mainRef as! AXUIElement
            if isWindowMovable(axWin),
               let tracked = makeTrackedWindow(axWindow: axWin, pid: pid, excludedBundleIDs: excludedBundleIDs),
               let rect = frame(of: axWin) {
                return (tracked, rect)
            }
        }

        for axWin in windows(forApp: axApp) {
            if isWindowMovable(axWin),
               let tracked = makeTrackedWindow(axWindow: axWin, pid: pid, excludedBundleIDs: excludedBundleIDs),
               let rect = frame(of: axWin) {
                return (tracked, rect)
            }
        }

        return nil
    }

    // MARK: - Window Frame Reading & Snapping

    /// Reads live WindowServer compositor bounds (`CGWindowListCopyWindowInfo`) in <0.1ms when `windowID`
    /// is known, falling back to `AXUIElement` frame queries.
    public func liveWindowFrame(for tracked: TrackedWindow) -> CGRect? {
        if let wid = tracked.windowID,
           wid != 0,
           let infoList = CGWindowListCopyWindowInfo([.optionIncludingWindow], wid) as? [[String: Any]],
           let entry = infoList.first,
           let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
           let cgBounds = CGRect(dictionaryRepresentation: boundsDict),
           cgBounds.width >= 40, cgBounds.height >= 40 {
            return cgBounds
        }
        return frame(of: tracked.axWindow)
    }

    public func frame(of axWindow: AXUIElement) -> CGRect? {
        guard let pos = position(of: axWindow),
              let sz = size(of: axWindow) else {
            return nil
        }
        return CGRect(origin: pos, size: sz)
    }

    public func position(of axWindow: AXUIElement) -> CGPoint? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axWindow, kAXPositionAttribute as CFString, &ref) == .success,
              let ref,
              CFGetTypeID(ref) == AXValueGetTypeID() else {
            return nil
        }
        var pt = CGPoint.zero
        guard AXValueGetValue(ref as! AXValue, .cgPoint, &pt) else { return nil }
        return pt
    }

    public func size(of axWindow: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &ref) == .success,
              let ref,
              CFGetTypeID(ref) == AXValueGetTypeID() else {
            return nil
        }
        var sz = CGSize.zero
        guard AXValueGetValue(ref as! AXValue, .cgSize, &sz) else { return nil }
        return sz
    }

    /// Snaps `tracked` to `targetCGRect` (Quartz top-left coordinates) using the 3-step `Size -> Position -> Size` sequence
    /// so cross-display transitions and minimum-size constraints resolve cleanly on macOS.
    public func snapWindow(
        _ tracked: TrackedWindow,
        toCGRect targetCGRect: CGRect,
        preDragFrame: CGRect? = nil,
        clampToDisplayCGRect: CGRect? = nil
    ) {
        AXUIElementSetMessagingTimeout(tracked.axWindow, messagingTimeoutSeconds)
        AXUIElementSetMessagingTimeout(tracked.axApp, messagingTimeoutSeconds)

        // Preserve original pre-snap frame if not already saved
        if preSnapFrames[tracked.windowKey] == nil {
            if let preDragFrame {
                preSnapFrames[tracked.windowKey] = preDragFrame
            } else if let current = frame(of: tracked.axWindow) {
                preSnapFrames[tracked.windowKey] = current
            }
        }

        // Temporarily disable AXEnhancedUserInterface if set (prevents Chromium/Electron/Zoom from overriding AX frame changes)
        let enhancedAttr = "AXEnhancedUserInterface" as CFString
        var wasEnhanced = false
        var enhancedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(tracked.axApp, enhancedAttr, &enhancedRef) == .success,
           let boolVal = enhancedRef as? Bool,
           boolVal == true {
            wasEnhanced = true
            AXUIElementSetAttributeValue(tracked.axApp, enhancedAttr, kCFBooleanFalse)
        }
        defer {
            if wasEnhanced {
                AXUIElementSetAttributeValue(tracked.axApp, enhancedAttr, kCFBooleanTrue)
            }
        }

        applySizePositionSize(axWindow: tracked.axWindow, rect: targetCGRect)

        // If window's minimum size kept it wider/taller than the zone, keep it cleanly inside the display's usable bounds
        if let bounds = clampToDisplayCGRect, let actual = frame(of: tracked.axWindow) {
            var adjustedOrigin = actual.origin
            var needsAdjust = false
            if actual.maxX > bounds.maxX + 1 {
                adjustedOrigin.x = max(bounds.minX, bounds.maxX - actual.width)
                needsAdjust = true
            }
            if actual.maxY > bounds.maxY + 1 {
                adjustedOrigin.y = max(bounds.minY, bounds.maxY - actual.height)
                needsAdjust = true
            }
            if needsAdjust {
                setPosition(adjustedOrigin, on: tracked.axWindow)
            }
        }

        ZoneLogger.shared.info("Snapped '\(tracked.appName)' (\(tracked.title)) to CG rect \(Int(targetCGRect.minX)),\(Int(targetCGRect.minY)) \(Int(targetCGRect.width))x\(Int(targetCGRect.height))")
    }

    /// Restores the saved pre-snap frame for `tracked` if available.
    @discardableResult
    public func restorePreSnapFrame(for tracked: TrackedWindow, centeredNearCGPoint cursorCG: CGPoint? = nil) -> Bool {
        guard let saved = preSnapFrames.removeValue(forKey: tracked.windowKey) else {
            return false
        }
        var target = saved
        if let cursorCG {
            // Keep cursor proportionally aligned along the title bar when restoring mid-drag/drop
            target.origin.x = (cursorCG.x - saved.width * 0.5).rounded()
            target.origin.y = max(24, (cursorCG.y - 16).rounded())
        }
        applySizePositionSize(axWindow: tracked.axWindow, rect: target)
        ZoneLogger.shared.info("Restored pre-snap frame for '\(tracked.appName)'")
        return true
    }

    public func hasSavedPreSnapFrame(for windowKey: String) -> Bool {
        preSnapFrames[windowKey] != nil
    }

    // MARK: - Workspace Scenes (Snapshot & Restore)

    public func captureWorkspaceScene(
        name: String,
        displays: [DisplayDescriptor],
        excludedBundleIDs: Set<String>
    ) -> WorkspaceScene {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
        var entries: [SceneWindowEntry] = []

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != ownPID {
            guard let bundleID = app.bundleIdentifier, !excludedBundleIDs.contains(bundleID) else { continue }
            let appName = app.localizedName ?? bundleID
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(axApp, messagingTimeoutSeconds)

            for axWin in windows(forApp: axApp) {
                guard isStandardVisibleWindow(axWin),
                      isWindowMovable(axWin),
                      let cgRect = frame(of: axWin),
                      cgRect.width >= 100, cgRect.height >= 80 else {
                    continue
                }

                guard let disp = ScreenGeometry.display(forCGRect: cgRect, in: displays) else { continue }
                let appKitRect = ScreenGeometry.cgRectToAppKit(cgRect, primaryHeight: h0)
                let vf = disp.visibleFrameAppKit
                guard vf.width > 1, vf.height > 1 else { continue }

                let nx = (appKitRect.minX - vf.minX) / vf.width
                let ny = (vf.maxY - appKitRect.maxY) / vf.height
                let nw = appKitRect.width / vf.width
                let nh = appKitRect.height / vf.height
                let norm = NormalizedRect(
                    x: Double(nx),
                    y: Double(ny),
                    width: Double(nw),
                    height: Double(nh)
                ).clamped(minSize: 0.05)

                let winTitle = stringAttribute(kAXTitleAttribute as CFString, of: axWin) ?? ""
                entries.append(
                    SceneWindowEntry(
                        bundleIdentifier: bundleID,
                        appName: appName,
                        windowTitleHint: winTitle,
                        displayID: disp.id,
                        normalizedRect: norm,
                        outerMargin: 0,
                        zoneSpacing: 0
                    )
                )
            }
        }

        ZoneLogger.shared.info("Captured scene '\(name)' with \(entries.count) windows.")
        return WorkspaceScene(name: name, entries: entries)
    }

    @discardableResult
    public func restoreWorkspaceScene(
        _ scene: WorkspaceScene,
        displays: [DisplayDescriptor],
        launchMissingApps: Bool = false
    ) -> Int {
        guard AXIsProcessTrusted(), !displays.isEmpty else { return 0 }

        if launchMissingApps {
            let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            let neededBundles = Set(scene.entries.map(\.bundleIdentifier))
            for bundleID in neededBundles where !runningBundles.contains(bundleID) {
                if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                    let cfg = NSWorkspace.OpenConfiguration()
                    cfg.activates = false
                    NSWorkspace.shared.openApplication(at: appURL, configuration: cfg, completionHandler: nil)
                }
            }
        }

        var usedWindowKeys = Set<String>()
        var restoredCount = 0

        for entry in scene.entries {
            guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == entry.bundleIdentifier }) else {
                continue
            }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(axApp, messagingTimeoutSeconds)

            let candidates = windows(forApp: axApp).compactMap { axWin -> TrackedWindow? in
                guard isStandardVisibleWindow(axWin), isWindowMovable(axWin) else { return nil }
                return makeTrackedWindow(axWindow: axWin, pid: app.processIdentifier, excludedBundleIDs: [])
            }.filter { !usedWindowKeys.contains($0.windowKey) }

            guard !candidates.isEmpty else { continue }

            let chosen: TrackedWindow = {
                if !entry.windowTitleHint.isEmpty,
                   let exact = candidates.first(where: { $0.title == entry.windowTitleHint }) {
                    return exact
                }
                if !entry.windowTitleHint.isEmpty,
                   let partial = candidates.first(where: {
                       $0.title.localizedCaseInsensitiveContains(entry.windowTitleHint) ||
                       entry.windowTitleHint.localizedCaseInsensitiveContains($0.title)
                   }) {
                    return partial
                }
                return candidates[0]
            }()

            usedWindowKeys.insert(chosen.windowKey)
            let targetDisplay = displays.first(where: { $0.id == entry.displayID })
                ?? displays.first(where: { $0.isPrimary })
                ?? displays[0]

            let cgRect = ScreenGeometry.zoneRectInCG(
                normalized: entry.normalizedRect,
                in: targetDisplay,
                allDisplays: displays,
                outerMargin: CGFloat(entry.outerMargin),
                zoneSpacing: CGFloat(entry.zoneSpacing)
            )
            snapWindow(chosen, toCGRect: cgRect)
            restoredCount += 1
        }

        ZoneLogger.shared.info("Restored \(restoredCount)/\(scene.entries.count) windows for scene '\(scene.name)'.")
        return restoredCount
    }

    // MARK: - Internal Helpers

    private func applySizePositionSize(axWindow: AXUIElement, rect: CGRect) {
        setSize(rect.size, on: axWindow)
        setPosition(rect.origin, on: axWindow)
        setSize(rect.size, on: axWindow)
    }

    private func setPosition(_ point: CGPoint, on axWindow: AXUIElement) {
        var pt = point
        if let val = AXValueCreate(.cgPoint, &pt) {
            AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, val)
        }
    }

    private func setSize(_ size: CGSize, on axWindow: AXUIElement) {
        var sz = size
        if let val = AXValueCreate(.cgSize, &sz) {
            AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, val)
        }
    }

    private func isWindowMovable(_ axWindow: AXUIElement) -> Bool {
        var posSettable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(axWindow, kAXPositionAttribute as CFString, &posSettable) == .success,
              posSettable.boolValue else {
            return false
        }
        if let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: axWindow) {
            if subrole == "AXSystemDialog" || subrole == "AXUnknown" {
                return false
            }
        }
        return true
    }

    private func isStandardVisibleWindow(_ axWindow: AXUIElement) -> Bool {
        var minRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axWindow, kAXMinimizedAttribute as CFString, &minRef) == .success,
           let minimized = minRef as? Bool,
           minimized {
            return false
        }
        if let role = stringAttribute(kAXRoleAttribute as CFString, of: axWindow), role != (kAXWindowRole as String) {
            return false
        }
        if let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: axWindow) {
            return subrole == (kAXStandardWindowSubrole as String) || subrole == "AXDialog"
        }
        return true
    }

    private func ascendToWindow(from element: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = element
        for _ in 0..<16 {
            guard let cur = current else { return nil }
            if let role = stringAttribute(kAXRoleAttribute as CFString, of: cur),
               role == (kAXWindowRole as String) {
                return cur
            }
            var winRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(cur, kAXWindowAttribute as CFString, &winRef) == .success,
               let winRef,
               CFGetTypeID(winRef) == AXUIElementGetTypeID() {
                return (winRef as! AXUIElement)
            }
            var parentRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(cur, kAXParentAttribute as CFString, &parentRef) == .success,
               let parentRef,
               CFGetTypeID(parentRef) == AXUIElementGetTypeID() {
                current = (parentRef as! AXUIElement)
            } else {
                return nil
            }
        }
        return nil
    }

    private func matchAXWindow(
        forPID pid: pid_t,
        targetBounds: CGRect,
        targetWindowID: UInt32?,
        excludedBundleIDs: Set<String>
    ) -> (window: TrackedWindow, frame: CGRect)? {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, messagingTimeoutSeconds)
        let axWins = windows(forApp: axApp)

        // Exact CGWindowID match if _AXUIElementGetWindow is available
        if let targetWindowID, let getter = axGetWindowID {
            for axWin in axWins {
                var wid: CGWindowID = 0
                if getter(axWin, &wid) == .success, wid == targetWindowID,
                   isWindowMovable(axWin),
                   let tracked = makeTrackedWindow(
                       axWindow: axWin,
                       pid: pid,
                       excludedBundleIDs: excludedBundleIDs,
                       knownWindowID: targetWindowID
                   ),
                   let rect = frame(of: axWin) {
                    return (tracked, rect)
                }
            }
        }

        // Geometric bounds match
        var best: (TrackedWindow, CGRect, CGFloat)?
        for axWin in axWins where isWindowMovable(axWin) {
            guard let rect = frame(of: axWin),
                  let tracked = makeTrackedWindow(
                      axWindow: axWin,
                      pid: pid,
                      excludedBundleIDs: excludedBundleIDs,
                      knownWindowID: targetWindowID
                  ) else {
                continue
            }
            let diff = abs(rect.minX - targetBounds.minX) +
                       abs(rect.minY - targetBounds.minY) +
                       abs(rect.width - targetBounds.width) +
                       abs(rect.height - targetBounds.height)
            if diff < 48 {
                if best == nil || diff < best!.2 {
                    best = (tracked, rect, diff)
                }
            }
        }
        if let best {
            return (best.0, best.1)
        }
        return nil
    }

    private func windows(forApp axApp: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &ref) == .success,
              let arr = ref as? [AXUIElement] else {
            return []
        }
        return arr
    }

    private func makeTrackedWindow(
        axWindow: AXUIElement,
        pid: pid_t,
        excludedBundleIDs: Set<String>,
        knownWindowID: CGWindowID? = nil
    ) -> TrackedWindow? {
        let runningApp = NSRunningApplication(processIdentifier: pid)
        let bundleID = runningApp?.bundleIdentifier ?? "pid.\(pid)"
        if excludedBundleIDs.contains(bundleID) {
            return nil
        }
        let appName = runningApp?.localizedName ?? bundleID
        let title = stringAttribute(kAXTitleAttribute as CFString, of: axWindow) ?? ""

        var resolvedWID: CGWindowID? = knownWindowID
        if resolvedWID == nil || resolvedWID == 0 {
            var wid: CGWindowID = 0
            if let getter = axGetWindowID, getter(axWindow, &wid) == .success, wid != 0 {
                resolvedWID = wid
            }
        }

        let windowKey: String
        if let wid = resolvedWID, wid != 0 {
            windowKey = "\(pid):wid:\(wid)"
        } else {
            let hash = CFHash(axWindow)
            windowKey = "\(pid):ax:\(hash)"
        }

        return TrackedWindow(
            axWindow: axWindow,
            axApp: AXUIElementCreateApplication(pid),
            pid: pid,
            windowID: resolvedWID,
            windowKey: windowKey,
            bundleIdentifier: bundleID,
            appName: appName,
            title: title
        )
    }

    private func stringAttribute(_ attr: CFString, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr, &ref) == .success,
              let str = ref as? String else {
            return nil
        }
        return str
    }
}

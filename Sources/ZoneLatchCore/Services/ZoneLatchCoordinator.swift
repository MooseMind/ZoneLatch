import AppKit
import Foundation

/// Executes keyboard-driven and CLI-driven window snapping operations against the focused window.
public final class ZoneLatchCoordinator {
    public static let shared = ZoneLatchCoordinator()

    private let configStore: ConfigStore
    private let accessibility: AccessibilityService
    private let overlayController: ZoneOverlayController

    public init(
        configStore: ConfigStore = .shared,
        accessibility: AccessibilityService = .shared,
        overlayController: ZoneOverlayController = .shared
    ) {
        self.configStore = configStore
        self.accessibility = accessibility
        self.overlayController = overlayController
    }

    /// Snaps the focused window into 1-based `zoneNumber` on its current display.
    @discardableResult
    public func snapFocusedWindow(toZoneNumber zoneNumber: Int) -> Bool {
        let cfg = configStore.config
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty,
              let (window, currentCGRect) = accessibility.focusedWindow(excludedBundleIDs: Set(cfg.excludedBundleIDs)),
              let display = ScreenGeometry.display(forCGRect: currentCGRect, in: displays) else {
            return false
        }

        let layout = cfg.activeLayout(for: display)
        guard let zone = layout.zones.first(where: { $0.number == zoneNumber }) ??
                         (zoneNumber >= 1 && zoneNumber <= layout.zones.count ? layout.zones[zoneNumber - 1] : nil) else {
            return false
        }

        snap(window: window, currentFrame: currentCGRect, to: zone.rect, in: display, layout: layout, allDisplays: displays)
        return true
    }

    /// Cycles the focused window to the next (`delta = +1`) or previous (`delta = -1`) zone on its current display.
    @discardableResult
    public func cycleFocusedWindowZone(delta: Int) -> Bool {
        let cfg = configStore.config
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty,
              let (window, currentCGRect) = accessibility.focusedWindow(excludedBundleIDs: Set(cfg.excludedBundleIDs)),
              let display = ScreenGeometry.display(forCGRect: currentCGRect, in: displays) else {
            return false
        }

        let layout = cfg.activeLayout(for: display)
        let ordered = layout.zones.sorted { $0.number < $1.number }
        guard !ordered.isEmpty else { return false }

        // Check if window currently matches one of the layout's zones closely
        var matchedIndex: Int?
        for (idx, z) in ordered.enumerated() {
            let zRect = ScreenGeometry.zoneRectInCG(
                normalized: z.rect,
                in: display,
                allDisplays: displays,
                outerMargin: CGFloat(layout.outerMargin),
                zoneSpacing: CGFloat(layout.zoneSpacing)
            )
            let diff = abs(currentCGRect.minX - zRect.minX) +
                       abs(currentCGRect.minY - zRect.minY) +
                       abs(currentCGRect.width - zRect.width) +
                       abs(currentCGRect.height - zRect.height)
            if diff < 36 {
                matchedIndex = idx
                break
            }
        }

        let targetIdx: Int
        if let matchedIndex {
            targetIdx = (matchedIndex + delta + ordered.count) % ordered.count
        } else {
            targetIdx = delta >= 0 ? 0 : (ordered.count - 1)
        }

        snap(window: window, currentFrame: currentCGRect, to: ordered[targetIdx].rect, in: display, layout: layout, allDisplays: displays)
        return true
    }

    /// Maximizes the focused window to fill the usable workspace (respecting layout `outerMargin`).
    @discardableResult
    public func maximizeFocusedWindow() -> Bool {
        let cfg = configStore.config
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty,
              let (window, currentCGRect) = accessibility.focusedWindow(excludedBundleIDs: Set(cfg.excludedBundleIDs)),
              let display = ScreenGeometry.display(forCGRect: currentCGRect, in: displays) else {
            return false
        }
        let layout = cfg.activeLayout(for: display)
        let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)
        snap(window: window, currentFrame: currentCGRect, to: full, in: display, layout: layout, allDisplays: displays)
        return true
    }

    /// Restores the focused window's pre-snap frame, or centers it at 70% x 75% if no pre-snap frame exists.
    @discardableResult
    public func restoreOrCenterFocusedWindow() -> Bool {
        let cfg = configStore.config
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty,
              let (window, currentCGRect) = accessibility.focusedWindow(excludedBundleIDs: Set(cfg.excludedBundleIDs)),
              let display = ScreenGeometry.display(forCGRect: currentCGRect, in: displays) else {
            return false
        }

        if accessibility.restorePreSnapFrame(for: window) {
            return true
        }

        let centered = NormalizedRect(x: 0.15, y: 0.125, width: 0.70, height: 0.75)
        let targetCG = ScreenGeometry.zoneRectInCG(
            normalized: centered,
            in: display,
            allDisplays: displays,
            outerMargin: 0,
            zoneSpacing: 0
        )
        accessibility.snapWindow(window, toCGRect: targetCG, preDragFrame: currentCGRect)
        return true
    }

    /// Moves the focused window to Zone 1 on the next/previous connected display.
    @discardableResult
    public func moveFocusedWindowToDisplay(delta: Int) -> Bool {
        let cfg = configStore.config
        let displays = ScreenGeometry.currentDisplays()
        guard displays.count >= 2,
              let (window, currentCGRect) = accessibility.focusedWindow(excludedBundleIDs: Set(cfg.excludedBundleIDs)),
              let currentDisplay = ScreenGeometry.display(forCGRect: currentCGRect, in: displays),
              let currentIdx = displays.firstIndex(of: currentDisplay) else {
            return false
        }

        let nextIdx = (currentIdx + delta + displays.count) % displays.count
        let targetDisplay = displays[nextIdx]
        let targetLayout = cfg.activeLayout(for: targetDisplay)
        let targetNorm = targetLayout.zones.sorted(by: { $0.number < $1.number }).first?.rect
            ?? NormalizedRect(x: 0, y: 0, width: 1, height: 1)

        snap(window: window, currentFrame: currentCGRect, to: targetNorm, in: targetDisplay, layout: targetLayout, allDisplays: displays)
        return true
    }

    /// Cycles the active layout on the display under the mouse cursor and briefly flashes the desktop zone preview.
    public func cycleActiveLayoutOnCursorDisplay(delta: Int = 1) {
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty,
              let targetDisplay = ScreenGeometry.display(containingAppKitPoint: NSEvent.mouseLocation, in: displays) else {
            return
        }
        let layouts = configStore.config.allLayouts
        guard !layouts.isEmpty else { return }
        let current = configStore.config.activeLayout(for: targetDisplay)
        let idx = layouts.firstIndex(where: { $0.id == current.id }) ?? 0
        let next = layouts[(idx + delta + layouts.count) % layouts.count]

        configStore.config.setActiveLayout(next.id, for: targetDisplay)
        overlayController.previewActiveLayouts(config: configStore.config, focusDisplayID: targetDisplay.id)
    }

    private func snap(
        window: TrackedWindow,
        currentFrame: CGRect,
        to normalizedRect: NormalizedRect,
        in display: DisplayDescriptor,
        layout: ZoneLayout,
        allDisplays: [DisplayDescriptor]
    ) {
        let targetCG = ScreenGeometry.zoneRectInCG(
            normalized: normalizedRect,
            in: display,
            allDisplays: allDisplays,
            outerMargin: CGFloat(layout.outerMargin),
            zoneSpacing: CGFloat(layout.zoneSpacing)
        )
        let h0 = ScreenGeometry.primaryScreenHeight(in: allDisplays)
        let clampCG = ScreenGeometry.appKitRectToCG(display.visibleFrameAppKit, primaryHeight: h0)
        accessibility.snapWindow(window, toCGRect: targetCG, preDragFrame: currentFrame, clampToDisplayCGRect: clampCG)
    }
}

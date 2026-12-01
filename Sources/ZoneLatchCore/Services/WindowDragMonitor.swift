import AppKit
import QuartzCore

public protocol ZoneOverlayPresenting: AnyObject {
    func showZones(
        displays: [DisplayDescriptor],
        activeDisplay: DisplayDescriptor,
        layoutForDisplay: @escaping (DisplayDescriptor) -> ZoneLayout,
        highlightedZones: [ZoneDefinition],
        themeColor: OverlayThemeColor,
        opacity: Double,
        showDimensions: Bool
    )
    func hideZones()
}

/// Passive global event state machine that detects genuine window drags (disambiguating them from text selection,
/// marquee drag, and corner/edge resizing), tracks Shift + Multi-Zone Span modifiers, and snaps windows on drop.
public final class WindowDragMonitor {
    private enum DragState {
        case idle
        case candidate(
            window: TrackedWindow,
            initialMouseCG: CGPoint,
            initialWindowFrameCG: CGRect,
            lastCheckTime: CFTimeInterval,
            reacquiredOnce: Bool
        )
        case confirmed(
            window: TrackedWindow,
            initialWindowFrameCG: CGRect,
            manualToggle: Bool,
            spanAnchorZoneID: UUID?,
            activeDisplay: DisplayDescriptor?,
            hoveredZones: [ZoneDefinition]
        )
    }

    private let configStore: ConfigStore
    private let accessibility: AccessibilityService
    private weak var overlayPresenter: ZoneOverlayPresenting?

    private var globalMouseDownMonitor: Any?
    private var globalMouseDragMonitor: Any?
    private var globalMouseUpMonitor: Any?
    private var globalRightClickMonitor: Any?
    private var globalFlagsMonitor: Any?
    private var globalScrollMonitor: Any?
    private var localFlagsMonitor: Any?
    private var localMouseUpMonitor: Any?

    private var state: DragState = .idle
    private var lastScrollCycleTime: CFTimeInterval = 0
    private var accumulatedScrollDelta: CGFloat = 0

    public init(
        configStore: ConfigStore = .shared,
        accessibility: AccessibilityService = .shared,
        overlayPresenter: ZoneOverlayPresenting? = nil
    ) {
        self.configStore = configStore
        self.accessibility = accessibility
        self.overlayPresenter = overlayPresenter
    }

    public func setOverlayPresenter(_ presenter: ZoneOverlayPresenting) {
        self.overlayPresenter = presenter
    }

    public func start() {
        stop()

        globalMouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleMouseDown(event)
        }
        globalMouseDragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] event in
            self?.handleMouseDragged(event)
        }
        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.handleMouseUp(event)
        }
        globalRightClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            self?.handleRightMouseDown(event)
        }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event.modifierFlags)
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScrollWheel(event)
        }

        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event.modifierFlags)
            return event
        }
        localMouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.handleMouseUp(event)
            return event
        }

        ZoneLogger.shared.info("WindowDragMonitor started.")
    }

    public func stop() {
        let monitors: [Any?] = [
            globalMouseDownMonitor,
            globalMouseDragMonitor,
            globalMouseUpMonitor,
            globalRightClickMonitor,
            globalFlagsMonitor,
            globalScrollMonitor,
            localFlagsMonitor,
            localMouseUpMonitor
        ]
        for monitor in monitors {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
        globalMouseDownMonitor = nil
        globalMouseDragMonitor = nil
        globalMouseUpMonitor = nil
        globalRightClickMonitor = nil
        globalFlagsMonitor = nil
        globalScrollMonitor = nil
        localFlagsMonitor = nil
        localMouseUpMonitor = nil
        resetDragState()
    }

    deinit {
        stop()
    }

    // MARK: - Event Handlers

    private func handleMouseDown(_ event: NSEvent) {
        let cfg = configStore.config
        guard cfg.isEnabled, accessibility.refreshTrustStatus() else {
            state = .idle
            return
        }

        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty else { return }

        let mouseAppKit = NSEvent.mouseLocation
        let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
        let mouseCG = ScreenGeometry.appKitPointToCG(mouseAppKit, primaryHeight: h0)
        let excluded = Set(cfg.excludedBundleIDs)

        if let (tracked, winFrame) = accessibility.windowAtPoint(cgPoint: mouseCG, excludedBundleIDs: excluded) {
            state = .candidate(
                window: tracked,
                initialMouseCG: mouseCG,
                initialWindowFrameCG: winFrame,
                lastCheckTime: 0,
                reacquiredOnce: false
            )
        } else {
            state = .idle
        }
    }

    private func handleMouseDragged(_ event: NSEvent) {
        let cfg = configStore.config
        guard cfg.isEnabled else {
            resetDragState()
            return
        }

        // Defensive check: ensure left mouse button is still pressed
        if (NSEvent.pressedMouseButtons & 1) == 0 {
            resetDragState()
            return
        }

        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty else { return }
        let mouseAppKit = NSEvent.mouseLocation
        let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
        let mouseCG = ScreenGeometry.appKitPointToCG(mouseAppKit, primaryHeight: h0)

        switch state {
        case .idle:
            return

        case .candidate(let window, let initialMouseCG, let initialWindowFrameCG, let lastCheckTime, let reacquiredOnce):
            let cursorDist = hypot(mouseCG.x - initialMouseCG.x, mouseCG.y - initialMouseCG.y)
            guard cursorDist >= 5.0 else { return }

            let now = CACurrentMediaTime()
            guard now - lastCheckTime >= 0.024 else { return }

            guard let currentFrame = accessibility.frame(of: window.axWindow) else {
                state = .idle
                return
            }

            let posDelta = hypot(
                currentFrame.minX - initialWindowFrameCG.minX,
                currentFrame.minY - initialWindowFrameCG.minY
            )
            let sizeDelta = hypot(
                currentFrame.width - initialWindowFrameCG.width,
                currentFrame.height - initialWindowFrameCG.height
            )

            // User is resizing a window edge/corner -> never trigger zone snapping
            if sizeDelta > 3.5 {
                state = .idle
                return
            }

            // Genuine window movement confirmed!
            if posDelta > 3.0 {
                state = .confirmed(
                    window: window,
                    initialWindowFrameCG: initialWindowFrameCG,
                    manualToggle: false,
                    spanAnchorZoneID: nil,
                    activeDisplay: nil,
                    hoveredZones: []
                )
                updateOverlayForConfirmedDrag(mouseAppKit: mouseAppKit, flags: event.modifierFlags, displays: displays)
                return
            }

            // Handle browser tab tear-off (cursor dragged >48pt without moving original window -> re-probe once)
            if cursorDist > 48 && !reacquiredOnce {
                let excluded = Set(cfg.excludedBundleIDs)
                if let (newWin, newFrame) = accessibility.windowAtPoint(cgPoint: mouseCG, excludedBundleIDs: excluded) {
                    state = .candidate(
                        window: newWin,
                        initialMouseCG: mouseCG,
                        initialWindowFrameCG: newFrame,
                        lastCheckTime: now,
                        reacquiredOnce: true
                    )
                } else {
                    state = .idle
                }
                return
            }

            // If cursor moved >130pt and window still hasn't budged, user is text-selecting or dragging content
            if cursorDist > 130 {
                state = .idle
                return
            }

            state = .candidate(
                window: window,
                initialMouseCG: initialMouseCG,
                initialWindowFrameCG: initialWindowFrameCG,
                lastCheckTime: now,
                reacquiredOnce: reacquiredOnce
            )

        case .confirmed:
            updateOverlayForConfirmedDrag(mouseAppKit: mouseAppKit, flags: event.modifierFlags, displays: displays)
        }
    }

    private func handleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        guard case .confirmed = state else { return }
        if (NSEvent.pressedMouseButtons & 1) == 0 {
            resetDragState()
            return
        }
        let displays = ScreenGeometry.currentDisplays()
        guard !displays.isEmpty else { return }
        updateOverlayForConfirmedDrag(mouseAppKit: NSEvent.mouseLocation, flags: flags, displays: displays)
    }

    private func handleRightMouseDown(_ event: NSEvent) {
        let cfg = configStore.config
        guard cfg.rightClickTogglesZonesWhileDragging else { return }
        guard case .confirmed(let window, let initFrame, let manualToggle, let anchorID, let disp, let zones) = state else {
            return
        }
        state = .confirmed(
            window: window,
            initialWindowFrameCG: initFrame,
            manualToggle: !manualToggle,
            spanAnchorZoneID: anchorID,
            activeDisplay: disp,
            hoveredZones: zones
        )
        let displays = ScreenGeometry.currentDisplays()
        updateOverlayForConfirmedDrag(mouseAppKit: NSEvent.mouseLocation, flags: event.modifierFlags, displays: displays)
    }

    private func handleScrollWheel(_ event: NSEvent) {
        let cfg = configStore.config
        guard cfg.scrollWheelCyclesLayoutsWhileDragging else { return }
        guard case .confirmed(_, _, let manualToggle, _, let activeDisp, _) = state else { return }

        let flags = NSEvent.modifierFlags
        let zonesActive = isZoneSnapActive(flags: flags, manualToggle: manualToggle, config: cfg)
        guard zonesActive, let display = activeDisp else { return }

        accumulatedScrollDelta += event.scrollingDeltaY
        let now = CACurrentMediaTime()
        guard abs(accumulatedScrollDelta) >= 12, now - lastScrollCycleTime >= 0.28 else { return }

        let direction = accumulatedScrollDelta < 0 ? 1 : -1
        accumulatedScrollDelta = 0
        lastScrollCycleTime = now

        let layouts = cfg.allLayouts
        guard layouts.count >= 2 else { return }
        let currentLayout = cfg.activeLayout(for: display)
        let currentIdx = layouts.firstIndex(where: { $0.id == currentLayout.id }) ?? 0
        let nextIdx = (currentIdx + direction + layouts.count) % layouts.count

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.configStore.config.setActiveLayout(layouts[nextIdx].id, for: display)
            let displays = ScreenGeometry.currentDisplays()
            self.updateOverlayForConfirmedDrag(mouseAppKit: NSEvent.mouseLocation, flags: NSEvent.modifierFlags, displays: displays)
        }
    }

    private func handleMouseUp(_ event: NSEvent) {
        let finalState = state
        resetDragState()

        guard case .confirmed(let window, let initialFrame, let manualToggle, _, let activeDisplay, let hoveredZones) = finalState else {
            return
        }

        let cfg = configStore.config
        let zonesActive = isZoneSnapActive(flags: event.modifierFlags, manualToggle: manualToggle, config: cfg)
        let displays = ScreenGeometry.currentDisplays()

        if zonesActive,
           let display = activeDisplay,
           !hoveredZones.isEmpty,
           let unionNormalized = NormalizedRect.boundingUnion(hoveredZones.map(\.rect)) {
            let layout = cfg.activeLayout(for: display)
            let targetCGRect = ScreenGeometry.zoneRectInCG(
                normalized: unionNormalized,
                in: display,
                allDisplays: displays,
                outerMargin: CGFloat(layout.outerMargin),
                zoneSpacing: CGFloat(layout.zoneSpacing)
            )
            let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
            let clampCGRect = ScreenGeometry.appKitRectToCG(display.visibleFrameAppKit, primaryHeight: h0)

            // Wait 20ms so WindowServer commits the native drag completion before applying the zone frame,
            // with an 85ms verification pass if an app briefly bounced back.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [accessibility] in
                accessibility.snapWindow(
                    window,
                    toCGRect: targetCGRect,
                    preDragFrame: initialFrame,
                    clampToDisplayCGRect: clampCGRect
                )
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                    if let after = accessibility.frame(of: window.axWindow) {
                        let drift = abs(after.minX - targetCGRect.minX) + abs(after.minY - targetCGRect.minY)
                        if drift > 12 && abs(after.width - targetCGRect.width) > 12 {
                            accessibility.snapWindow(
                                window,
                                toCGRect: targetCGRect,
                                preDragFrame: initialFrame,
                                clampToDisplayCGRect: clampCGRect
                            )
                        }
                    }
                }
            }
        } else if !zonesActive && cfg.restoreSizeWhenDraggingOutOfZone && accessibility.hasSavedPreSnapFrame(for: window.windowKey) {
            let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
            let dropCG = ScreenGeometry.appKitPointToCG(NSEvent.mouseLocation, primaryHeight: h0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [accessibility] in
                accessibility.restorePreSnapFrame(for: window, centeredNearCGPoint: dropCG)
            }
        }
    }

    // MARK: - Overlay Evaluation

    private func updateOverlayForConfirmedDrag(
        mouseAppKit: CGPoint,
        flags: NSEvent.ModifierFlags,
        displays: [DisplayDescriptor]
    ) {
        guard case .confirmed(let window, let initFrame, let manualToggle, var anchorID, _, _) = state else {
            return
        }
        let cfg = configStore.config
        let active = isZoneSnapActive(flags: flags, manualToggle: manualToggle, config: cfg)

        guard active, let currentDisplay = ScreenGeometry.display(containingAppKitPoint: mouseAppKit, in: displays) else {
            state = .confirmed(
                window: window,
                initialWindowFrameCG: initFrame,
                manualToggle: manualToggle,
                spanAnchorZoneID: nil,
                activeDisplay: nil,
                hoveredZones: []
            )
            overlayPresenter?.hideZones()
            return
        }

        let layout = cfg.activeLayout(for: currentDisplay)
        let spanWanted = (cfg.spanModifier.rawValue != cfg.dragModifier.rawValue) && cfg.spanModifier.isSatisfied(by: flags)

        if spanWanted {
            if anchorID == nil || !layout.zones.contains(where: { $0.id == anchorID }) {
                let singleHit = layout.hitTest(appKitPoint: mouseAppKit, in: currentDisplay, anchorZoneID: nil, enableBorderSpanning: false)
                anchorID = singleHit.first?.id
            }
        } else {
            anchorID = nil
        }

        let matchedZones = layout.hitTest(
            appKitPoint: mouseAppKit,
            in: currentDisplay,
            anchorZoneID: anchorID,
            enableBorderSpanning: anchorID == nil && cfg.enableZoneBorderSpanning
        )

        state = .confirmed(
            window: window,
            initialWindowFrameCG: initFrame,
            manualToggle: manualToggle,
            spanAnchorZoneID: anchorID,
            activeDisplay: currentDisplay,
            hoveredZones: matchedZones
        )

        overlayPresenter?.showZones(
            displays: displays,
            activeDisplay: currentDisplay,
            layoutForDisplay: { cfg.activeLayout(for: $0) },
            highlightedZones: matchedZones,
            themeColor: cfg.overlayColor,
            opacity: cfg.overlayOpacity,
            showDimensions: cfg.showZoneDimensionsOnHover
        )
    }

    private func isZoneSnapActive(
        flags: NSEvent.ModifierFlags,
        manualToggle: Bool,
        config: ZoneLatchConfig
    ) -> Bool {
        let modifierActive = config.dragModifier.isSatisfied(by: flags)
        return modifierActive != manualToggle
    }

    private func resetDragState() {
        state = .idle
        accumulatedScrollDelta = 0
        overlayPresenter?.hideZones()
    }
}

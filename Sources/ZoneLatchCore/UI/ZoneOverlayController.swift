import AppKit
import QuartzCore

public final class ZoneOverlayController: ZoneOverlayPresenting {
    public static let shared = ZoneOverlayController()

    public var idleBufferReleaseDelay: TimeInterval = 3.0
    public var activePanelCount: Int { panelsByDisplayID.count }

    private var panelsByDisplayID: [UInt32: NSPanel] = [:]
    private var viewsByDisplayID: [UInt32: ZoneOverlayCanvasView] = [:]
    private var previewDismissWorkItem: DispatchWorkItem?
    private var idleReleaseWorkItem: DispatchWorkItem?
    private var presentationGeneration: UInt64 = 0
    private var isShowingDragOverlay = false

    public init() {}

    public func showZones(
        displays: [DisplayDescriptor],
        activeDisplay: DisplayDescriptor,
        layoutForDisplay: @escaping (DisplayDescriptor) -> ZoneLayout,
        highlightedZones: [ZoneDefinition],
        themeColor: OverlayThemeColor,
        opacity: Double,
        showDimensions: Bool
    ) {
        if !Thread.isMainThread {
            DispatchQueue.main.async {
                self.showZones(
                    displays: displays,
                    activeDisplay: activeDisplay,
                    layoutForDisplay: layoutForDisplay,
                    highlightedZones: highlightedZones,
                    themeColor: themeColor,
                    opacity: opacity,
                    showDimensions: showDimensions
                )
            }
            return
        }

        autoreleasepool {
            presentationGeneration &+= 1
            previewDismissWorkItem?.cancel()
            previewDismissWorkItem = nil
            idleReleaseWorkItem?.cancel()
            idleReleaseWorkItem = nil
            isShowingDragOverlay = true

            syncPanels(with: displays)

            for disp in displays {
                guard let panel = panelsByDisplayID[disp.displayID],
                      let canvas = viewsByDisplayID[disp.displayID] else {
                    continue
                }
                let layout = layoutForDisplay(disp)
                let isCurrent = (disp.displayID == activeDisplay.displayID)

                canvas.configure(
                    display: disp,
                    layout: layout,
                    highlightedZones: isCurrent ? highlightedZones : [],
                    isActiveDisplay: isCurrent,
                    accentColor: themeColor.nsColor,
                    masterOpacity: CGFloat(opacity),
                    showDimensions: showDimensions,
                    showHeaderBanner: isCurrent
                )

                if panel.frame != disp.frameAppKit {
                    panel.setFrame(disp.frameAppKit, display: true)
                }
                if !panel.isVisible {
                    panel.alphaValue = 0.0
                    panel.orderFrontRegardless()
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.10
                        panel.animator().alphaValue = 1.0
                    }
                } else if panel.alphaValue < 0.99 {
                    panel.alphaValue = 1.0
                }
            }
        }
    }

    public func hideZones() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { self.hideZones() }
            return
        }

        autoreleasepool {
            let hadVisibleOrPending = isShowingDragOverlay
                || previewDismissWorkItem != nil
                || panelsByDisplayID.values.contains(where: \.isVisible)

            guard hadVisibleOrPending else {
                if !panelsByDisplayID.isEmpty && idleReleaseWorkItem == nil {
                    scheduleIdleBufferRelease()
                }
                return
            }

            presentationGeneration &+= 1
            previewDismissWorkItem?.cancel()
            previewDismissWorkItem = nil
            isShowingDragOverlay = false
            for panel in panelsByDisplayID.values where panel.isVisible {
                panel.orderOut(nil)
            }
            scheduleIdleBufferRelease()
        }
    }

    /// Flashes a brief non-interactive desktop preview of the active layout(s) when switching layouts or clicking Preview.
    public func previewActiveLayouts(config: ZoneLatchConfig, focusDisplayID: String? = nil, duration: TimeInterval = 1.35) {
        if !Thread.isMainThread {
            DispatchQueue.main.async {
                self.previewActiveLayouts(config: config, focusDisplayID: focusDisplayID, duration: duration)
            }
            return
        }
        autoreleasepool {
            guard !isShowingDragOverlay else { return }

            presentationGeneration &+= 1
            let generation = presentationGeneration
            idleReleaseWorkItem?.cancel()
            idleReleaseWorkItem = nil
            previewDismissWorkItem?.cancel()
            previewDismissWorkItem = nil

            let displays = ScreenGeometry.currentDisplays()
            guard !displays.isEmpty else { return }
            syncPanels(with: displays)

            for disp in displays {
                if let focusDisplayID, disp.id != focusDisplayID {
                    panelsByDisplayID[disp.displayID]?.orderOut(nil)
                    continue
                }
                guard let panel = panelsByDisplayID[disp.displayID],
                      let canvas = viewsByDisplayID[disp.displayID] else { continue }

                let layout = config.activeLayout(for: disp)
                canvas.configure(
                    display: disp,
                    layout: layout,
                    highlightedZones: [],
                    isActiveDisplay: true,
                    accentColor: config.overlayColor.nsColor,
                    masterOpacity: CGFloat(config.overlayOpacity),
                    showDimensions: config.showZoneDimensionsOnHover,
                    showHeaderBanner: true,
                    bannerOverride: "Active Layout: \(layout.name) (\(layout.zones.count) Zones)"
                )
                panel.setFrame(disp.frameAppKit, display: true)
                panel.alphaValue = 0.0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.12
                    panel.animator().alphaValue = 1.0
                }
            }

            let item = DispatchWorkItem { [weak self] in
                guard let self,
                      self.presentationGeneration == generation,
                      !self.isShowingDragOverlay else { return }
                self.previewDismissWorkItem = nil
                let visiblePanels = self.panelsByDisplayID.values.filter(\.isVisible)
                guard !visiblePanels.isEmpty else {
                    self.scheduleIdleBufferRelease()
                    return
                }

                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.18
                    for panel in visiblePanels {
                        panel.animator().alphaValue = 0.0
                    }
                }, completionHandler: {
                    DispatchQueue.main.async {
                        guard self.presentationGeneration == generation,
                              !self.isShowingDragOverlay else { return }
                        for panel in visiblePanels {
                            panel.orderOut(nil)
                        }
                        self.scheduleIdleBufferRelease()
                    }
                })
            }
            previewDismissWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
        }
    }

    private func scheduleIdleBufferRelease() {
        idleReleaseWorkItem?.cancel()
        idleReleaseWorkItem = nil
        guard !panelsByDisplayID.isEmpty else {
            return
        }

        let generation = presentationGeneration
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.presentationGeneration == generation else { return }
            self.idleReleaseWorkItem = nil
            self.releaseIdlePanels()
        }
        idleReleaseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + idleBufferReleaseDelay, execute: item)
    }

    /// Releases hidden full-screen overlay `NSPanel` backing buffers when idle to keep RSS low on high-DPI/ultrawide displays.
    public func releaseIdlePanels() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { self.releaseIdlePanels() }
            return
        }
        idleReleaseWorkItem?.cancel()
        idleReleaseWorkItem = nil

        guard !isShowingDragOverlay,
              !panelsByDisplayID.values.contains(where: \.isVisible),
              !panelsByDisplayID.isEmpty else {
            return
        }

        autoreleasepool {
            for panel in panelsByDisplayID.values {
                panel.orderOut(nil)
                panel.contentView?.layer?.contents = nil
                panel.contentView = nil
                panel.close()
            }
            panelsByDisplayID.removeAll()
            viewsByDisplayID.removeAll()
        }
        CATransaction.flush()
    }

    private func syncPanels(with displays: [DisplayDescriptor]) {
        let validIDs = Set(displays.map(\.displayID))
        for (id, panel) in panelsByDisplayID where !validIDs.contains(id) {
            panel.orderOut(nil)
            panel.close()
            panelsByDisplayID.removeValue(forKey: id)
            viewsByDisplayID.removeValue(forKey: id)
        }

        let screens = NSScreen.screens
        for disp in displays where panelsByDisplayID[disp.displayID] == nil {
            let matchingScreen = screens.first { screen in
                let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                return num == disp.displayID
            }
            let panel = NSPanel(
                contentRect: disp.frameAppKit,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false,
                screen: matchingScreen
            )
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)) + 25)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false

            let canvas = ZoneOverlayCanvasView(frame: NSRect(origin: .zero, size: disp.frameAppKit.size))
            canvas.autoresizingMask = [.width, .height]
            panel.contentView = canvas

            panelsByDisplayID[disp.displayID] = panel
            viewsByDisplayID[disp.displayID] = canvas
        }
    }
}

// MARK: - Custom High-Performance AppKit Zone Canvas

private final class ZoneOverlayCanvasView: NSView {
    private var display: DisplayDescriptor?
    private var layout: ZoneLayout?
    private var highlightedZones: [ZoneDefinition] = []
    private var isActiveDisplay: Bool = true
    private var accentColor: NSColor = .systemBlue
    private var masterOpacity: CGFloat = 0.90
    private var showDimensions: Bool = true
    private var showHeaderBanner: Bool = true
    private var bannerOverride: String?

    func configure(
        display: DisplayDescriptor,
        layout: ZoneLayout,
        highlightedZones: [ZoneDefinition],
        isActiveDisplay: Bool,
        accentColor: NSColor,
        masterOpacity: CGFloat,
        showDimensions: Bool,
        showHeaderBanner: Bool,
        bannerOverride: String? = nil
    ) {
        self.display = display
        self.layout = layout
        self.highlightedZones = highlightedZones
        self.isActiveDisplay = isActiveDisplay
        self.accentColor = accentColor
        self.masterOpacity = max(0.25, min(1.0, masterOpacity))
        self.showDimensions = showDimensions
        self.showHeaderBanner = showHeaderBanner
        self.bannerOverride = bannerOverride
        self.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let display, let layout else { return }

        let screenOrigin = display.frameAppKit.origin
        let highlightedIDs = Set(highlightedZones.map(\.id))
        let displayDimFactor: CGFloat = isActiveDisplay ? 1.0 : 0.55
        let alphaScale = masterOpacity * displayDimFactor

        // 1. Draw all individual zones in the layout
        for zone in layout.zones {
            let screenRect = ScreenGeometry.zoneRectInAppKit(
                normalized: zone.rect,
                in: display,
                outerMargin: CGFloat(layout.outerMargin),
                zoneSpacing: CGFloat(layout.zoneSpacing)
            )
            let localRect = screenRect.offsetBy(dx: -screenOrigin.x, dy: -screenOrigin.y)
            let isPartofHighlight = highlightedIDs.contains(zone.id)

            let path = NSBezierPath(roundedRect: localRect, xRadius: 12, yRadius: 12)

            // Subtle dark glass backing + soft accent wash
            NSColor(calibratedWhite: 0.06, alpha: 0.34 * alphaScale).setFill()
            path.fill()

            accentColor.withAlphaComponent((isPartofHighlight ? 0.08 : 0.12) * alphaScale).setFill()
            path.fill()

            // Crisp zone border
            let strokePath = NSBezierPath(roundedRect: localRect.insetBy(dx: 0.75, dy: 0.75), xRadius: 11.5, yRadius: 11.5)
            strokePath.lineWidth = 1.5
            if !isPartofHighlight {
                let dash: [CGFloat] = [7, 5]
                strokePath.setLineDash(dash, count: dash.count, phase: 0)
            }
            accentColor.withAlphaComponent(0.58 * alphaScale).setStroke()
            strokePath.stroke()

            // Zone Number Badge (dimmed if multi-zone span card is drawn over it)
            if !isPartofHighlight || highlightedZones.count > 1 {
                drawZoneBadge(
                    number: zone.number,
                    label: zone.name,
                    in: localRect,
                    alpha: (isPartofHighlight ? 0.45 : 0.92) * alphaScale
                )
            }
        }

        // 2. Draw Active Target Snap Preview (Single Zone or Spanned Multi-Zone Bounding Rect!)
        if isActiveDisplay,
           !highlightedZones.isEmpty,
           let unionNormalized = NormalizedRect.boundingUnion(highlightedZones.map(\.rect)) {
            let targetScreenRect = ScreenGeometry.zoneRectInAppKit(
                normalized: unionNormalized,
                in: display,
                outerMargin: CGFloat(layout.outerMargin),
                zoneSpacing: CGFloat(layout.zoneSpacing)
            )
            let targetLocalRect = targetScreenRect.offsetBy(dx: -screenOrigin.x, dy: -screenOrigin.y)

            let highlightPath = NSBezierPath(roundedRect: targetLocalRect, xRadius: 13, yRadius: 13)
            accentColor.withAlphaComponent(0.30 * masterOpacity).setFill()
            highlightPath.fill()

            // Inner white specular rim
            let innerRim = NSBezierPath(roundedRect: targetLocalRect.insetBy(dx: 2.5, dy: 2.5), xRadius: 11, yRadius: 11)
            innerRim.lineWidth = 1.0
            NSColor.white.withAlphaComponent(0.32 * masterOpacity).setStroke()
            innerRim.stroke()

            // Bright outer accent border
            let outerBorder = NSBezierPath(roundedRect: targetLocalRect.insetBy(dx: 1.25, dy: 1.25), xRadius: 12, yRadius: 12)
            outerBorder.lineWidth = 2.6
            accentColor.withAlphaComponent(0.98 * masterOpacity).setStroke()
            outerBorder.stroke()

            // Target Center Pill
            let titleText: String
            if highlightedZones.count == 1, let single = highlightedZones.first {
                titleText = single.name.isEmpty ? "Zone \(single.number)" : "Zone \(single.number) • \(single.name)"
            } else {
                let nums = highlightedZones.map { String($0.number) }.joined(separator: " + ")
                titleText = "Span Zones \(nums)"
            }

            let subtitleText: String? = showDimensions
                ? "\(Int(targetScreenRect.width)) × \(Int(targetScreenRect.height)) pt"
                : nil

            drawTargetHUD(title: titleText, subtitle: subtitleText, in: targetLocalRect)
        }

        // 3. Draw Top-Center Layout Indicator Pill on Active Display
        if showHeaderBanner {
            let usableLocal = display.visibleFrameAppKit.offsetBy(dx: -screenOrigin.x, dy: -screenOrigin.y)
            let bannerText = bannerOverride ?? "\(layout.name)  •  ⌃ + Drag to Span  •  Scroll to Cycle Layout"
            drawTopBanner(text: bannerText, in: usableLocal)
        }
    }

    private func drawZoneBadge(number: Int, label: String, in rect: NSRect, alpha: CGFloat) {
        guard rect.width >= 70, rect.height >= 60 else { return }
        let badgeDiameter: CGFloat = 34
        let badgeRect = NSRect(
            x: rect.midX - badgeDiameter / 2,
            y: rect.midY - badgeDiameter / 2 + (label.isEmpty ? 0 : 10),
            width: badgeDiameter,
            height: badgeDiameter
        )

        let circle = NSBezierPath(ovalIn: badgeRect)
        NSColor(calibratedWhite: 0.10, alpha: 0.78 * alpha).setFill()
        circle.fill()
        accentColor.withAlphaComponent(0.80 * alpha).setStroke()
        circle.lineWidth = 1.5
        circle.stroke()

        let numAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(alpha)
        ]
        let numStr = NSString(string: "\(number)")
        let numSize = numStr.size(withAttributes: numAttrs)
        numStr.draw(
            at: NSPoint(x: badgeRect.midX - numSize.width / 2, y: badgeRect.midY - numSize.height / 2),
            withAttributes: numAttrs
        )

        if !label.isEmpty && rect.width >= 130 && rect.height >= 95 {
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.82 * alpha)
            ]
            let nsLabel = NSString(string: label)
            let labelSize = nsLabel.size(withAttributes: labelAttrs)
            nsLabel.draw(
                at: NSPoint(x: rect.midX - labelSize.width / 2, y: badgeRect.minY - labelSize.height - 5),
                withAttributes: labelAttrs
            )
        }
    }

    private func drawTargetHUD(title: String, subtitle: String?, in rect: NSRect) {
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.82)
        ]

        let nsTitle = NSString(string: title)
        let titleSize = nsTitle.size(withAttributes: titleAttrs)

        var subSize = NSSize.zero
        if let subtitle {
            subSize = NSString(string: subtitle).size(withAttributes: subAttrs)
        }

        let contentWidth = max(titleSize.width, subSize.width)
        let contentHeight = titleSize.height + (subtitle != nil ? subSize.height + 2 : 0)
        let pillWidth = min(rect.width - 16, contentWidth + 32)
        let pillHeight = contentHeight + 18
        guard pillWidth > 60, rect.height > pillHeight + 12 else { return }

        let pillRect = NSRect(
            x: rect.midX - pillWidth / 2,
            y: rect.midY - pillHeight / 2,
            width: pillWidth,
            height: pillHeight
        )

        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillHeight / 2, yRadius: pillHeight / 2)
        NSColor(calibratedWhite: 0.08, alpha: 0.86 * masterOpacity).setFill()
        pillPath.fill()

        accentColor.withAlphaComponent(0.95 * masterOpacity).setStroke()
        pillPath.lineWidth = 1.5
        pillPath.stroke()

        let titleY = subtitle != nil
            ? pillRect.midY + 1
            : pillRect.midY - titleSize.height / 2
        nsTitle.draw(
            at: NSPoint(x: pillRect.midX - titleSize.width / 2, y: titleY),
            withAttributes: titleAttrs
        )

        if let subtitle {
            let nsSub = NSString(string: subtitle)
            nsSub.draw(
                at: NSPoint(x: pillRect.midX - subSize.width / 2, y: pillRect.minY + 8),
                withAttributes: subAttrs
            )
        }
    }

    private func drawTopBanner(text: String, in usableRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95)
        ]
        let nsText = NSString(string: text)
        let textSize = nsText.size(withAttributes: attrs)
        let pillWidth = textSize.width + 28
        let pillHeight: CGFloat = 28
        let pillRect = NSRect(
            x: usableRect.midX - pillWidth / 2,
            y: usableRect.maxY - pillHeight - 14,
            width: pillWidth,
            height: pillHeight
        )

        let path = NSBezierPath(roundedRect: pillRect, xRadius: 14, yRadius: 14)
        NSColor(calibratedWhite: 0.07, alpha: 0.84 * masterOpacity).setFill()
        path.fill()

        NSColor.white.withAlphaComponent(0.22 * masterOpacity).setStroke()
        path.lineWidth = 1.0
        path.stroke()

        nsText.draw(
            at: NSPoint(x: pillRect.midX - textSize.width / 2, y: pillRect.midY - textSize.height / 2),
            withAttributes: attrs
        )
    }
}

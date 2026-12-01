import AppKit
import CoreGraphics
import Foundation

/// Top-left normalized rectangle within a display's usable frame (`[0, 1]` on both axes).
/// `(0, 0)` represents the top-left of the screen's usable area; `(1, 1)` represents bottom-right.
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2.0 }
    public var midY: Double { y + height / 2.0 }
    public var area: Double { max(0, width) * max(0, height) }

    public func contains(point: CGPoint) -> Bool {
        let px = Double(point.x)
        let py = Double(point.y)
        return px >= minX && px <= maxX && py >= minY && py <= maxY
    }

    public func union(with other: NormalizedRect) -> NormalizedRect {
        let left = min(minX, other.minX)
        let top = min(minY, other.minY)
        let right = max(maxX, other.maxX)
        let bottom = max(maxY, other.maxY)
        return NormalizedRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    public static func boundingUnion(_ rects: [NormalizedRect]) -> NormalizedRect? {
        guard var acc = rects.first else { return nil }
        for rect in rects.dropFirst() {
            acc = acc.union(with: rect)
        }
        return acc
    }

    public func clamped(minSize: Double = 0.05) -> NormalizedRect {
        let w = min(1.0, max(minSize, width))
        let h = min(1.0, max(minSize, height))
        let cx = min(1.0 - w, max(0.0, x))
        let cy = min(1.0 - h, max(0.0, y))
        return NormalizedRect(
            x: (cx * 10000).rounded() / 10000,
            y: (cy * 10000).rounded() / 10000,
            width: (w * 10000).rounded() / 10000,
            height: (h * 10000).rounded() / 10000
        )
    }

    public func intersectsInterior(of other: NormalizedRect, epsilon: Double = 0.002) -> Bool {
        let overlapX = min(maxX, other.maxX) - max(minX, other.minX)
        let overlapY = min(maxY, other.maxY) - max(minY, other.minY)
        return overlapX > epsilon && overlapY > epsilon
    }

    /// Returns true if two zones share an adjacent vertical or horizontal edge segment.
    public func sharesEdge(with other: NormalizedRect, tolerance: Double = 0.015) -> Bool {
        let verticalTouch = abs(maxX - other.minX) <= tolerance || abs(other.maxX - minX) <= tolerance
        let overlapY = min(maxY, other.maxY) - max(minY, other.minY)
        if verticalTouch && overlapY > 0.05 {
            return true
        }
        let horizontalTouch = abs(maxY - other.minY) <= tolerance || abs(other.maxY - minY) <= tolerance
        let overlapX = min(maxX, other.maxX) - max(minX, other.minX)
        return horizontalTouch && overlapX > 0.05
    }
}

/// Value-type snapshot of a display's geometry in AppKit screen coordinates.
public struct DisplayDescriptor: Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let hardwareFingerprint: String
    public let displayID: UInt32
    public let name: String
    public let frameAppKit: CGRect
    public let visibleFrameAppKit: CGRect
    public let isPrimary: Bool

    public init(
        id: String,
        hardwareFingerprint: String = "",
        displayID: UInt32,
        name: String,
        frameAppKit: CGRect,
        visibleFrameAppKit: CGRect,
        isPrimary: Bool
    ) {
        self.id = id
        self.hardwareFingerprint = hardwareFingerprint.isEmpty ? id : hardwareFingerprint
        self.displayID = displayID
        self.name = name
        self.frameAppKit = frameAppKit
        self.visibleFrameAppKit = visibleFrameAppKit
        self.isPrimary = isPrimary
    }

    public var aspectRatio: CGFloat {
        guard frameAppKit.height > 0 else { return 16.0 / 9.0 }
        return frameAppKit.width / frameAppKit.height
    }

    public var resolutionSummary: String {
        "\(Int(frameAppKit.width))×\(Int(frameAppKit.height))"
    }
}

/// Pure, multi-monitor coordinate conversion and zone geometry calculator.
public enum ScreenGeometry {
    /// Extracts `DisplayDescriptor` snapshots from all active `NSScreen` instances.
    public static func currentDisplays() -> [DisplayDescriptor] {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return [] }
        return screens.enumerated().map { idx, screen in
            let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? UInt32(idx)
            let uuidString: String
            if let cfUUID = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() {
                uuidString = CFUUIDCreateString(nil, cfUUID) as String
            } else {
                uuidString = "\(screen.localizedName)-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
            }
            let fingerprint: String
            if CGDisplayIsBuiltin(number) != 0 {
                fingerprint = "builtin-apple-display"
            } else {
                let vendor = CGDisplayVendorNumber(number)
                let model = CGDisplayModelNumber(number)
                let serial = CGDisplaySerialNumber(number)
                fingerprint = "ext-\(vendor)-\(model)-\(serial)-\(screen.localizedName)"
            }
            let isPrimary = (idx == 0) || (abs(screen.frame.origin.x) < 0.5 && abs(screen.frame.origin.y) < 0.5)
            return DisplayDescriptor(
                id: uuidString,
                hardwareFingerprint: fingerprint,
                displayID: number,
                name: screen.localizedName,
                frameAppKit: screen.frame,
                visibleFrameAppKit: screen.visibleFrame,
                isPrimary: isPrimary
            )
        }
    }

    /// Returns the height of the primary display (origin == .zero in AppKit), used to flip between AppKit and Quartz/AX coordinates.
    public static func primaryScreenHeight(in displays: [DisplayDescriptor]) -> CGFloat {
        if let primary = displays.first(where: { $0.isPrimary }) {
            return primary.frameAppKit.height
        }
        return displays.first?.frameAppKit.height ?? 1080
    }

    /// Converts an AppKit screen point (bottom-left origin) to CoreGraphics/AX coordinates (top-left origin of primary display).
    public static func appKitPointToCG(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    /// Converts a CoreGraphics/AX point (top-left origin of primary display) to AppKit screen coordinates (bottom-left origin).
    public static func cgPointToAppKit(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    /// Converts an AppKit screen rectangle to CoreGraphics/Accessibility coordinates.
    public static func appKitRectToCG(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryHeight - (rect.origin.y + rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Converts a CoreGraphics/Accessibility rectangle to AppKit screen coordinates.
    public static func cgRectToAppKit(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryHeight - (rect.origin.y + rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Finds the display containing an AppKit point, falling back to nearest display.
    public static func display(containingAppKitPoint point: CGPoint, in displays: [DisplayDescriptor]) -> DisplayDescriptor? {
        if let exact = displays.first(where: { $0.frameAppKit.contains(point) }) {
            return exact
        }
        return displays.min(by: { distanceSquared(point, to: $0.frameAppKit) < distanceSquared(point, to: $1.frameAppKit) })
    }

    /// Finds the display containing the center of a CoreGraphics/AX window rect.
    public static func display(forCGRect cgRect: CGRect, in displays: [DisplayDescriptor]) -> DisplayDescriptor? {
        let h0 = primaryScreenHeight(in: displays)
        let appKitRect = cgRectToAppKit(cgRect, primaryHeight: h0)
        let center = CGPoint(x: appKitRect.midX, y: appKitRect.midY)
        return display(containingAppKitPoint: center, in: displays)
    }

    /// Converts an AppKit screen point into a top-left normalized point `[0, 1]` relative to the display's `visibleFrameAppKit` inset by `outerMargin`.
    public static func normalizedPoint(
        forAppKitPoint point: CGPoint,
        in display: DisplayDescriptor,
        outerMargin: CGFloat
    ) -> CGPoint {
        let usable = usableVisibleFrame(for: display, outerMargin: outerMargin)
        guard usable.width > 1, usable.height > 1 else { return CGPoint(x: 0.5, y: 0.5) }
        let nx = (point.x - usable.minX) / usable.width
        let ny = (usable.maxY - point.y) / usable.height
        return CGPoint(x: nx, y: ny)
    }

    /// Computes the pixel-aligned AppKit screen rectangle for a `NormalizedRect` on `display`, applying `outerMargin` on outer edges and `zoneSpacing` on interior boundaries.
    public static func zoneRectInAppKit(
        normalized: NormalizedRect,
        in display: DisplayDescriptor,
        outerMargin: CGFloat,
        zoneSpacing: CGFloat
    ) -> CGRect {
        let usable = usableVisibleFrame(for: display, outerMargin: outerMargin)
        let halfGap = max(0, zoneSpacing) / 2.0
        let edgeEpsilon = 0.002

        var left = usable.minX + CGFloat(normalized.minX) * usable.width
        var right = usable.minX + CGFloat(normalized.maxX) * usable.width
        var top = usable.maxY - CGFloat(normalized.minY) * usable.height
        var bottom = usable.maxY - CGFloat(normalized.maxY) * usable.height

        if normalized.minX > edgeEpsilon {
            left += halfGap
        }
        if normalized.maxX < (1.0 - edgeEpsilon) {
            right -= halfGap
        }
        if normalized.minY > edgeEpsilon {
            top -= halfGap
        }
        if normalized.maxY < (1.0 - edgeEpsilon) {
            bottom += halfGap
        }

        let roundedLeft = left.rounded()
        let roundedBottom = bottom.rounded()
        let roundedWidth = max(60, (right - left).rounded())
        let roundedHeight = max(60, (top - bottom).rounded())

        return CGRect(x: roundedLeft, y: roundedBottom, width: roundedWidth, height: roundedHeight)
    }

    /// Computes the CoreGraphics/AX screen rectangle for a `NormalizedRect` on `display`.
    public static func zoneRectInCG(
        normalized: NormalizedRect,
        in display: DisplayDescriptor,
        allDisplays: [DisplayDescriptor],
        outerMargin: CGFloat,
        zoneSpacing: CGFloat
    ) -> CGRect {
        let appKitRect = zoneRectInAppKit(
            normalized: normalized,
            in: display,
            outerMargin: outerMargin,
            zoneSpacing: zoneSpacing
        )
        let h0 = primaryScreenHeight(in: allDisplays)
        return appKitRectToCG(appKitRect, primaryHeight: h0)
    }

    public static func usableVisibleFrame(for display: DisplayDescriptor, outerMargin: CGFloat) -> CGRect {
        let margin = max(0, outerMargin)
        let vf = display.visibleFrameAppKit
        if vf.width <= margin * 2 + 100 || vf.height <= margin * 2 + 100 {
            return vf
        }
        return vf.insetBy(dx: margin, dy: margin)
    }

    private static func distanceSquared(_ p: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX)
        let dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return dx * dx + dy * dy
    }
}

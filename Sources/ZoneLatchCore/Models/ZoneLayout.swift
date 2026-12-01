import CoreGraphics
import Foundation

public enum LayoutKind: String, Codable, CaseIterable, Sendable {
    case grid
    case canvas

    public var title: String {
        switch self {
        case .grid: return "Grid"
        case .canvas: return "Canvas"
        }
    }
}

public enum SplitAxis: String, Codable, CaseIterable, Sendable {
    case vertical   // Splits a zone into Left + Right columns
    case horizontal // Splits a zone into Top + Bottom rows
}

public struct ZoneDefinition: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var number: Int
    public var name: String
    public var rect: NormalizedRect

    public init(
        id: UUID = UUID(),
        number: Int,
        name: String = "",
        rect: NormalizedRect
    ) {
        self.id = id
        self.number = number
        self.name = name
        self.rect = rect
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        number = (try? c.decodeIfPresent(Int.self, forKey: .number)) ?? 1
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        rect = try c.decode(NormalizedRect.self, forKey: .rect)
    }

    public var displayTitle: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Zone \(number)" : name
    }
}

public struct ZoneLayout: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var subtitle: String
    public var kind: LayoutKind
    public var isBuiltIn: Bool
    public var outerMargin: Double
    public var zoneSpacing: Double
    public var zones: [ZoneDefinition]

    public init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        kind: LayoutKind = .grid,
        isBuiltIn: Bool = false,
        outerMargin: Double = 8,
        zoneSpacing: Double = 8,
        zones: [ZoneDefinition]
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.kind = kind
        self.isBuiltIn = isBuiltIn
        self.outerMargin = outerMargin
        self.zoneSpacing = zoneSpacing
        self.zones = zones
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Custom Layout"
        subtitle = (try? c.decodeIfPresent(String.self, forKey: .subtitle)) ?? ""
        kind = (try? c.decodeIfPresent(LayoutKind.self, forKey: .kind)) ?? .grid
        isBuiltIn = (try? c.decodeIfPresent(Bool.self, forKey: .isBuiltIn)) ?? false
        outerMargin = (try? c.decodeIfPresent(Double.self, forKey: .outerMargin)) ?? 8
        zoneSpacing = (try? c.decodeIfPresent(Double.self, forKey: .zoneSpacing)) ?? 8
        zones = (try? c.decodeIfPresent([ZoneDefinition].self, forKey: .zones)) ?? [
            ZoneDefinition(number: 1, rect: NormalizedRect(x: 0, y: 0, width: 1, height: 1))
        ]
    }

    // MARK: - Hit Testing & Border Span Detection

    /// Hit-tests which zone(s) should highlight at an AppKit screen cursor point.
    /// Supports:
    /// 1. Explicit multi-zone spanning (`anchorZoneID != nil` -> union of anchor zone + hovered zone)
    /// 2. Optional border-hover spanning (hovering within `borderSpanRadius` points of a shared boundary between 2 adjacent zones)
    /// 3. Single-zone hit testing (smallest matching zone first so nested/canvas zones remain reachable)
    public func hitTest(
        appKitPoint: CGPoint,
        in display: DisplayDescriptor,
        anchorZoneID: UUID? = nil,
        enableBorderSpanning: Bool = false,
        borderSpanRadius: CGFloat = 14
    ) -> [ZoneDefinition] {
        guard !zones.isEmpty else { return [] }

        let zoneFrames: [(ZoneDefinition, CGRect)] = zones.map { zone in
            let rect = ScreenGeometry.zoneRectInAppKit(
                normalized: zone.rect,
                in: display,
                outerMargin: CGFloat(outerMargin),
                zoneSpacing: CGFloat(zoneSpacing)
            )
            return (zone, rect)
        }

        // Find primary hovered zone (including slight tolerance so gaps still feel responsive)
        let directMatches = zoneFrames
            .filter { $0.1.contains(appKitPoint) }
            .sorted { ($0.1.width * $0.1.height) < ($1.1.width * $1.1.height) }

        let expandedMatches: [(ZoneDefinition, CGRect)] = {
            if !directMatches.isEmpty { return directMatches }
            let pad = max(8, CGFloat(zoneSpacing) + 4)
            return zoneFrames
                .filter { $0.1.insetBy(dx: -pad, dy: -pad).contains(appKitPoint) }
                .sorted { distanceSquared(appKitPoint, to: $0.1) < distanceSquared(appKitPoint, to: $1.1) }
        }()

        guard let currentMatch = expandedMatches.first?.0 else {
            return []
        }

        // 1. Explicit modifier-based multi-zone span (e.g., Shift + Control)
        if let anchorID = anchorZoneID,
           let anchorZone = zones.first(where: { $0.id == anchorID }) {
            if anchorZone.id == currentMatch.id {
                return [currentMatch]
            }
            let hull = anchorZone.rect.union(with: currentMatch.rect)
            // Include all zones enclosed within or substantially overlapping the anchor..current hull
            let spanned = zones.filter { z in
                z.id == anchorZone.id || z.id == currentMatch.id || z.rect.intersectsInterior(of: hull, epsilon: 0.02)
            }
            return spanned.sorted { $0.number < $1.number }
        }

        // 2. Optional border-hover spanning between two adjacent zones (when hovering right in the gutter/border)
        if enableBorderSpanning && kind == .grid && zones.count >= 2 {
            if let borderPair = detectBorderSpanPair(
                at: appKitPoint,
                zoneFrames: zoneFrames,
                radius: max(borderSpanRadius, CGFloat(zoneSpacing) / 2.0 + 10)
            ) {
                return borderPair
            }
        }

        return [currentMatch]
    }

    private func detectBorderSpanPair(
        at point: CGPoint,
        zoneFrames: [(ZoneDefinition, CGRect)],
        radius: CGFloat
    ) -> [ZoneDefinition]? {
        var bestPair: ([ZoneDefinition], CGFloat)?
        for i in 0..<zoneFrames.count {
            for j in (i + 1)..<zoneFrames.count {
                let (z1, r1) = zoneFrames[i]
                let (z2, r2) = zoneFrames[j]
                guard z1.rect.sharesEdge(with: z2.rect) else { continue }

                // Check vertical shared seam (left/right neighbors)
                let seamX1 = abs(r1.maxX - r2.minX)
                let seamX2 = abs(r2.maxX - r1.minX)
                let overlapMinY = max(r1.minY, r2.minY)
                let overlapMaxY = min(r1.maxY, r2.maxY)
                if overlapMaxY - overlapMinY > 24 {
                    if seamX1 <= max(40, radius * 2.5) {
                        let midX = (r1.maxX + r2.minX) / 2.0
                        let dist = abs(point.x - midX)
                        if dist <= radius && point.y >= overlapMinY && point.y <= overlapMaxY {
                            if bestPair == nil || dist < bestPair!.1 {
                                bestPair = ([z1, z2].sorted { $0.number < $1.number }, dist)
                            }
                        }
                    } else if seamX2 <= max(40, radius * 2.5) {
                        let midX = (r2.maxX + r1.minX) / 2.0
                        let dist = abs(point.x - midX)
                        if dist <= radius && point.y >= overlapMinY && point.y <= overlapMaxY {
                            if bestPair == nil || dist < bestPair!.1 {
                                bestPair = ([z1, z2].sorted { $0.number < $1.number }, dist)
                            }
                        }
                    }
                }

                // Check horizontal shared seam (top/bottom neighbors)
                let seamY1 = abs(r1.maxY - r2.minY)
                let seamY2 = abs(r2.maxY - r1.minY)
                let overlapMinX = max(r1.minX, r2.minX)
                let overlapMaxX = min(r1.maxX, r2.maxX)
                if overlapMaxX - overlapMinX > 24 {
                    if seamY1 <= max(40, radius * 2.5) {
                        let midY = (r1.maxY + r2.minY) / 2.0
                        let dist = abs(point.y - midY)
                        if dist <= radius && point.x >= overlapMinX && point.x <= overlapMaxX {
                            if bestPair == nil || dist < bestPair!.1 {
                                bestPair = ([z1, z2].sorted { $0.number < $1.number }, dist)
                            }
                        }
                    } else if seamY2 <= max(40, radius * 2.5) {
                        let midY = (r2.maxY + r1.minY) / 2.0
                        let dist = abs(point.y - midY)
                        if dist <= radius && point.x >= overlapMinX && point.x <= overlapMaxX {
                            if bestPair == nil || dist < bestPair!.1 {
                                bestPair = ([z1, z2].sorted { $0.number < $1.number }, dist)
                            }
                        }
                    }
                }
            }
        }
        return bestPair?.0
    }

    private func distanceSquared(_ p: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX)
        let dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return dx * dx + dy * dy
    }

    // MARK: - Grid & Canvas Editing Operations

    /// Splits a single zone along `axis` at relative `ratio` in `(0.15...0.85)` and renumbers all zones cleanly.
    public func splittingZone(id zoneID: UUID, axis: SplitAxis, ratio: Double = 0.5) -> ZoneLayout {
        guard let idx = zones.firstIndex(where: { $0.id == zoneID }) else { return self }
        let target = zones[idx]
        let clampedRatio = min(0.85, max(0.15, ratio))

        let firstRect: NormalizedRect
        let secondRect: NormalizedRect

        switch axis {
        case .vertical:
            let w1 = target.rect.width * clampedRatio
            let w2 = target.rect.width - w1
            guard w1 >= 0.06, w2 >= 0.06 else { return self }
            firstRect = NormalizedRect(x: target.rect.x, y: target.rect.y, width: w1, height: target.rect.height)
            secondRect = NormalizedRect(x: target.rect.x + w1, y: target.rect.y, width: w2, height: target.rect.height)
        case .horizontal:
            let h1 = target.rect.height * clampedRatio
            let h2 = target.rect.height - h1
            guard h1 >= 0.06, h2 >= 0.06 else { return self }
            firstRect = NormalizedRect(x: target.rect.x, y: target.rect.y, width: target.rect.width, height: h1)
            secondRect = NormalizedRect(x: target.rect.x, y: target.rect.y + h1, width: target.rect.width, height: h2)
        }

        var updated = self
        updated.zones.remove(at: idx)
        updated.zones.insert(ZoneDefinition(number: 1, rect: firstRect.clamped(minSize: 0.05)), at: idx)
        updated.zones.insert(ZoneDefinition(number: 2, rect: secondRect.clamped(minSize: 0.05)), at: idx + 1)
        updated.renumberZonesInReadingOrder()
        return updated
    }

    /// Merges two or more zones into their bounding rectangle, removing any interior zones subsumed by the merged rectangle in grid mode.
    public func mergingZones(ids: Set<UUID>) -> ZoneLayout? {
        let selected = zones.filter { ids.contains($0.id) }
        guard selected.count >= 2,
              let mergedRect = NormalizedRect.boundingUnion(selected.map(\.rect)) else {
            return nil
        }

        var updated = self
        if kind == .grid {
            // Remove selected zones plus any grid cell completely enclosed inside the bounding union
            updated.zones.removeAll { z in
                ids.contains(z.id) || mergedRect.intersectsInterior(of: z.rect, epsilon: 0.01)
            }
        } else {
            updated.zones.removeAll { ids.contains($0.id) }
        }
        updated.zones.append(ZoneDefinition(number: 1, rect: mergedRect.clamped(minSize: 0.05)))
        updated.renumberZonesInReadingOrder()
        return updated
    }

    /// Moves a shared internal grid seam (`axis == .vertical` moves an `x` seam; `axis == .horizontal` moves a `y` seam) to `newPosition`.
    public func movingGridSeam(
        axis: SplitAxis,
        from originalPosition: Double,
        to newPosition: Double,
        tolerance: Double = 0.012,
        minZoneSize: Double = 0.08
    ) -> ZoneLayout {
        var updated = self
        switch axis {
        case .vertical:
            var minAllowed = 0.0
            var maxAllowed = 1.0
            for z in zones {
                if abs(z.rect.maxX - originalPosition) <= tolerance {
                    minAllowed = max(minAllowed, z.rect.minX + minZoneSize)
                } else if abs(z.rect.minX - originalPosition) <= tolerance {
                    maxAllowed = min(maxAllowed, z.rect.maxX - minZoneSize)
                }
            }
            guard minAllowed <= maxAllowed else { return self }
            let targetX = min(maxAllowed, max(minAllowed, newPosition))
            for i in updated.zones.indices {
                if abs(updated.zones[i].rect.maxX - originalPosition) <= tolerance {
                    updated.zones[i].rect.width = targetX - updated.zones[i].rect.x
                } else if abs(updated.zones[i].rect.minX - originalPosition) <= tolerance {
                    let oldMaxX = updated.zones[i].rect.maxX
                    updated.zones[i].rect.x = targetX
                    updated.zones[i].rect.width = oldMaxX - targetX
                }
            }
        case .horizontal:
            var minAllowed = 0.0
            var maxAllowed = 1.0
            for z in zones {
                if abs(z.rect.maxY - originalPosition) <= tolerance {
                    minAllowed = max(minAllowed, z.rect.minY + minZoneSize)
                } else if abs(z.rect.minY - originalPosition) <= tolerance {
                    maxAllowed = min(maxAllowed, z.rect.maxY - minZoneSize)
                }
            }
            guard minAllowed <= maxAllowed else { return self }
            let targetY = min(maxAllowed, max(minAllowed, newPosition))
            for i in updated.zones.indices {
                if abs(updated.zones[i].rect.maxY - originalPosition) <= tolerance {
                    updated.zones[i].rect.height = targetY - updated.zones[i].rect.y
                } else if abs(updated.zones[i].rect.minY - originalPosition) <= tolerance {
                    let oldMaxY = updated.zones[i].rect.maxY
                    updated.zones[i].rect.y = targetY
                    updated.zones[i].rect.height = oldMaxY - targetY
                }
            }
        }
        return updated
    }

    public mutating func renumberZonesInReadingOrder() {
        zones.sort { a, b in
            if abs(a.rect.minY - b.rect.minY) > 0.04 {
                return a.rect.minY < b.rect.minY
            }
            return a.rect.minX < b.rect.minX
        }
        for idx in zones.indices {
            zones[idx].number = idx + 1
        }
    }

    public func duplicatedAsCustom(named customName: String? = nil) -> ZoneLayout {
        ZoneLayout(
            id: UUID(),
            name: customName ?? "\(name) Copy",
            subtitle: "Custom \(kind.title) Layout",
            kind: kind,
            isBuiltIn: false,
            outerMargin: outerMargin,
            zoneSpacing: zoneSpacing,
            zones: zones.map { ZoneDefinition(id: UUID(), number: $0.number, name: $0.name, rect: $0.rect) }
        )
    }

    // MARK: - Deterministic Built-In Templates (PowerToys FancyZones + Ultrawide Classics)

    public static let priorityGridID = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
    public static let columns2ID     = UUID(uuidString: "10000000-0000-0000-0000-000000000002")!
    public static let columns3ID     = UUID(uuidString: "10000000-0000-0000-0000-000000000003")!
    public static let columns4ID     = UUID(uuidString: "10000000-0000-0000-0000-000000000010")!
    public static let focusStackID   = UUID(uuidString: "10000000-0000-0000-0000-000000000004")!
    public static let quartersID     = UUID(uuidString: "10000000-0000-0000-0000-000000000005")!
    public static let sixthsID       = UUID(uuidString: "10000000-0000-0000-0000-000000000006")!
    public static let rows2ID        = UUID(uuidString: "10000000-0000-0000-0000-000000000007")!
    public static let ultrawideProID = UUID(uuidString: "10000000-0000-0000-0000-000000000008")!
    public static let superUltrawideCockpitID = UUID(uuidString: "10000000-0000-0000-0000-000000000011")!
    public static let canvasFocusID  = UUID(uuidString: "10000000-0000-0000-0000-000000000009")!

    public static let builtInTemplates: [ZoneLayout] = [
        ZoneLayout(
            id: priorityGridID,
            name: "Priority Grid",
            subtitle: "25% Left • 50% Center • 25% Right",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Left Wing", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.25, height: 1.0)),
                ZoneDefinition(number: 2, name: "Primary", rect: NormalizedRect(x: 0.25, y: 0.0, width: 0.50, height: 1.0)),
                ZoneDefinition(number: 3, name: "Right Wing", rect: NormalizedRect(x: 0.75, y: 0.0, width: 0.25, height: 1.0))
            ]
        ),
        ZoneLayout(
            id: columns2ID,
            name: "Columns (2)",
            subtitle: "50% / 50% Side-by-Side",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)),
                ZoneDefinition(number: 2, name: "Right", rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0))
            ]
        ),
        ZoneLayout(
            id: columns3ID,
            name: "Columns (3)",
            subtitle: "Equal Thirds",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 1.0 / 3.0, height: 1.0)),
                ZoneDefinition(number: 2, name: "Center", rect: NormalizedRect(x: 1.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 1.0)),
                ZoneDefinition(number: 3, name: "Right", rect: NormalizedRect(x: 2.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 1.0))
            ]
        ),
        ZoneLayout(
            id: columns4ID,
            name: "Columns (4)",
            subtitle: "Four Equal 25% Columns (32:9 Ideal)",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Far Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.25, height: 1.0)),
                ZoneDefinition(number: 2, name: "Center Left", rect: NormalizedRect(x: 0.25, y: 0.0, width: 0.25, height: 1.0)),
                ZoneDefinition(number: 3, name: "Center Right", rect: NormalizedRect(x: 0.50, y: 0.0, width: 0.25, height: 1.0)),
                ZoneDefinition(number: 4, name: "Far Right", rect: NormalizedRect(x: 0.75, y: 0.0, width: 0.25, height: 1.0))
            ]
        ),
        ZoneLayout(
            id: superUltrawideCockpitID,
            name: "32:9 Cockpit",
            subtitle: "25% Stacked Left • 50% Hero • 25% Stacked Right",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Top Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.25, height: 0.5)),
                ZoneDefinition(number: 2, name: "Bottom Left", rect: NormalizedRect(x: 0.0, y: 0.5, width: 0.25, height: 0.5)),
                ZoneDefinition(number: 3, name: "Center Hero", rect: NormalizedRect(x: 0.25, y: 0.0, width: 0.50, height: 1.0)),
                ZoneDefinition(number: 4, name: "Top Right", rect: NormalizedRect(x: 0.75, y: 0.0, width: 0.25, height: 0.5)),
                ZoneDefinition(number: 5, name: "Bottom Right", rect: NormalizedRect(x: 0.75, y: 0.5, width: 0.25, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: focusStackID,
            name: "Focus + Stack",
            subtitle: "65% Main • 35% Stacked Sidebar",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Main", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.65, height: 1.0)),
                ZoneDefinition(number: 2, name: "Top Right", rect: NormalizedRect(x: 0.65, y: 0.0, width: 0.35, height: 0.5)),
                ZoneDefinition(number: 3, name: "Bottom Right", rect: NormalizedRect(x: 0.65, y: 0.5, width: 0.35, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: quartersID,
            name: "Grid (2×2)",
            subtitle: "Four Equal Quadrants",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Top Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)),
                ZoneDefinition(number: 2, name: "Top Right", rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5)),
                ZoneDefinition(number: 3, name: "Bottom Left", rect: NormalizedRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5)),
                ZoneDefinition(number: 4, name: "Bottom Right", rect: NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: sixthsID,
            name: "Grid (3×2)",
            subtitle: "Six Equal Cells",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, rect: NormalizedRect(x: 0.0, y: 0.0, width: 1.0 / 3.0, height: 0.5)),
                ZoneDefinition(number: 2, rect: NormalizedRect(x: 1.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 0.5)),
                ZoneDefinition(number: 3, rect: NormalizedRect(x: 2.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 0.5)),
                ZoneDefinition(number: 4, rect: NormalizedRect(x: 0.0, y: 0.5, width: 1.0 / 3.0, height: 0.5)),
                ZoneDefinition(number: 5, rect: NormalizedRect(x: 1.0 / 3.0, y: 0.5, width: 1.0 / 3.0, height: 0.5)),
                ZoneDefinition(number: 6, rect: NormalizedRect(x: 2.0 / 3.0, y: 0.5, width: 1.0 / 3.0, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: rows2ID,
            name: "Rows (2)",
            subtitle: "50% Top / 50% Bottom",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Top", rect: NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 0.5)),
                ZoneDefinition(number: 2, name: "Bottom", rect: NormalizedRect(x: 0.0, y: 0.5, width: 1.0, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: ultrawideProID,
            name: "Ultrawide Studio",
            subtitle: "22% Left • 56% Hero • Stacked Right",
            kind: .grid,
            isBuiltIn: true,
            outerMargin: 8,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Left Dock", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.22, height: 1.0)),
                ZoneDefinition(number: 2, name: "Center Stage", rect: NormalizedRect(x: 0.22, y: 0.0, width: 0.56, height: 1.0)),
                ZoneDefinition(number: 3, name: "Top Right", rect: NormalizedRect(x: 0.78, y: 0.0, width: 0.22, height: 0.5)),
                ZoneDefinition(number: 4, name: "Bottom Right", rect: NormalizedRect(x: 0.78, y: 0.5, width: 0.22, height: 0.5))
            ]
        ),
        ZoneLayout(
            id: canvasFocusID,
            name: "Canvas Focus",
            subtitle: "Overlapping Hero + Side Wings",
            kind: .canvas,
            isBuiltIn: true,
            outerMargin: 10,
            zoneSpacing: 8,
            zones: [
                ZoneDefinition(number: 1, name: "Left Reference", rect: NormalizedRect(x: 0.0, y: 0.04, width: 0.45, height: 0.92)),
                ZoneDefinition(number: 2, name: "Hero Focus", rect: NormalizedRect(x: 0.14, y: 0.02, width: 0.72, height: 0.96)),
                ZoneDefinition(number: 3, name: "Right Reference", rect: NormalizedRect(x: 0.55, y: 0.04, width: 0.45, height: 0.92))
            ]
        )
    ]
}

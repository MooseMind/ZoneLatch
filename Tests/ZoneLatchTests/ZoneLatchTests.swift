import AppKit
import CoreGraphics
import Foundation
import XCTest
@testable import ZoneLatchCore

final class ZoneLatchTests: XCTestCase {

    // MARK: - Multi-Monitor AppKit <-> CoreGraphics Coordinate Math

    func testMultiMonitorCoordinateConversions() {
        let primary = DisplayDescriptor(
            id: "disp-main",
            displayID: 1,
            name: "Built-in Retina",
            frameAppKit: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrameAppKit: CGRect(x: 0, y: 60, width: 2560, height: 1355), // 25pt menu bar, 60pt Dock
            isPrimary: true
        )
        let upperExternal = DisplayDescriptor(
            id: "disp-top",
            displayID: 2,
            name: "Studio Display Top",
            frameAppKit: CGRect(x: 0, y: 1440, width: 2560, height: 1440),
            visibleFrameAppKit: CGRect(x: 0, y: 1440, width: 2560, height: 1415),
            isPrimary: false
        )
        let rightSmaller = DisplayDescriptor(
            id: "disp-right",
            displayID: 3,
            name: "Side 1080p",
            frameAppKit: CGRect(x: 2560, y: 0, width: 1920, height: 1080),
            visibleFrameAppKit: CGRect(x: 2560, y: 0, width: 1920, height: 1055),
            isPrimary: false
        )

        let displays = [primary, upperExternal, rightSmaller]
        let h0 = ScreenGeometry.primaryScreenHeight(in: displays)
        XCTAssertEqual(h0, 1440)

        // 1. Upper monitor top-left in AppKit is (0, 2880) -> must map to CG (0, -1440)
        let upperRectCG = ScreenGeometry.appKitRectToCG(upperExternal.frameAppKit, primaryHeight: h0)
        XCTAssertEqual(upperRectCG, CGRect(x: 0, y: -1440, width: 2560, height: 1440))
        XCTAssertEqual(ScreenGeometry.cgRectToAppKit(upperRectCG, primaryHeight: h0), upperExternal.frameAppKit)

        // 2. Right 1080p monitor aligned at AppKit y=0 (bottom) has top at y=1080 -> in CG its top y is 1440 - 1080 = 360
        let rightRectCG = ScreenGeometry.appKitRectToCG(rightSmaller.frameAppKit, primaryHeight: h0)
        XCTAssertEqual(rightRectCG, CGRect(x: 2560, y: 360, width: 1920, height: 1080))

        // 3. Display resolution for a CG window on the right monitor
        let windowOnRightCG = CGRect(x: 2700, y: 450, width: 800, height: 600)
        let detected = ScreenGeometry.display(forCGRect: windowOnRightCG, in: displays)
        XCTAssertEqual(detected?.id, "disp-right")
    }

    // MARK: - Margin, Interior Gutter Spacing & Spanning Math

    func testOuterMarginAndInteriorGutterMath() {
        let display = DisplayDescriptor(
            id: "main",
            displayID: 1,
            name: "Primary",
            frameAppKit: CGRect(x: 0, y: 0, width: 2000, height: 1000),
            visibleFrameAppKit: CGRect(x: 0, y: 0, width: 2000, height: 1000),
            isPrimary: true
        )

        let leftNorm = NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)
        let rightNorm = NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0)

        let leftRect = ScreenGeometry.zoneRectInAppKit(
            normalized: leftNorm,
            in: display,
            outerMargin: 10,
            zoneSpacing: 12
        )
        let rightRect = ScreenGeometry.zoneRectInAppKit(
            normalized: rightNorm,
            in: display,
            outerMargin: 10,
            zoneSpacing: 12
        )

        // Outer margins = 10 on left, top, right, bottom; interior gap between leftRect.maxX and rightRect.minX = 12
        XCTAssertEqual(leftRect.minX, 10)
        XCTAssertEqual(leftRect.minY, 10)
        XCTAssertEqual(leftRect.maxY, 990)
        XCTAssertEqual(rightRect.maxX, 1990)
        XCTAssertEqual(rightRect.minX - leftRect.maxX, 12)

        // Spanning both zones must produce the full usable area [10..1990] with zero interior gap loss
        let spannedNorm = leftNorm.union(with: rightNorm)
        let spannedRect = ScreenGeometry.zoneRectInAppKit(
            normalized: spannedNorm,
            in: display,
            outerMargin: 10,
            zoneSpacing: 12
        )
        XCTAssertEqual(spannedRect, CGRect(x: 10, y: 10, width: 1980, height: 980))
    }

    // MARK: - Hit Testing, Multi-Zone Anchor Span & Shared Border Hover Span

    func testHitTestingSingleSpanAndBorderHover() {
        let display = DisplayDescriptor(
            id: "main",
            displayID: 1,
            name: "Primary",
            frameAppKit: CGRect(x: 0, y: 0, width: 2000, height: 1000),
            visibleFrameAppKit: CGRect(x: 0, y: 0, width: 2000, height: 1000),
            isPrimary: true
        )
        let priority = ZoneLayout.builtInTemplates.first { $0.id == ZoneLayout.priorityGridID }!

        // Center of screen (1000, 500) -> Zone 2 (Primary)
        let singleHit = priority.hitTest(appKitPoint: CGPoint(x: 1000, y: 500), in: display)
        XCTAssertEqual(singleHit.map(\.number), [2])

        // Anchor in Zone 1 (x=200), drag cursor to Zone 3 (x=1800) -> must span Zones 1, 2, and 3!
        let zone1ID = priority.zones.first { $0.number == 1 }!.id
        let spanHit = priority.hitTest(
            appKitPoint: CGPoint(x: 1800, y: 500),
            in: display,
            anchorZoneID: zone1ID,
            enableBorderSpanning: false
        )
        XCTAssertEqual(spanHit.map(\.number), [1, 2, 3])

        // Hover directly on the seam between Zone 1 (0..25%) and Zone 2 (25%..75%) -> x ≈ 504 with outerMargin=8
        // Usable width = 1984, 25% seam = 8 + 0.25 * 1984 = 504
        let borderHit = priority.hitTest(
            appKitPoint: CGPoint(x: 504, y: 500),
            in: display,
            anchorZoneID: nil,
            enableBorderSpanning: true
        )
        XCTAssertEqual(borderHit.map(\.number), [1, 2])
    }

    // MARK: - Grid Split, Merge, and Seam Resizing

    func testGridSplitMergeAndSeamMove() {
        var layout = ZoneLayout.builtInTemplates.first { $0.id == ZoneLayout.columns2ID }!
            .duplicatedAsCustom(named: "Test Grid")

        XCTAssertEqual(layout.zones.count, 2)

        // Split right column horizontally into top-right and bottom-right (creating Focus + Stack)
        let rightZoneID = layout.zones[1].id
        layout = layout.splittingZone(id: rightZoneID, axis: .horizontal, ratio: 0.5)
        XCTAssertEqual(layout.zones.count, 3)

        // Total normalized area must still equal 1.0
        let totalArea = layout.zones.map(\.rect.area).reduce(0, +)
        XCTAssertEqual(totalArea, 1.0, accuracy: 0.001)

        // Move the shared vertical seam at x = 0.5 to x = 0.65 -> left zone becomes 0.65 wide, both right stacked zones start at 0.65 with width 0.35!
        layout = layout.movingGridSeam(axis: .vertical, from: 0.5, to: 0.65)
        let leftZone = layout.zones.first { $0.rect.minX < 0.01 }!
        let rightZones = layout.zones.filter { abs($0.rect.minX - 0.65) < 0.01 }
        XCTAssertEqual(leftZone.rect.width, 0.65, accuracy: 0.005)
        XCTAssertEqual(rightZones.count, 2)
        for rz in rightZones {
            XCTAssertEqual(rz.rect.width, 0.35, accuracy: 0.005)
        }

        // Merge the two right stacked zones back into a single right column
        let rightIDs = Set(rightZones.map(\.id))
        let merged = layout.mergingZones(ids: rightIDs)
        XCTAssertNotNil(merged)
        XCTAssertEqual(merged?.zones.count, 2)
        XCTAssertEqual(merged!.zones.map(\.rect.area).reduce(0, +), 1.0, accuracy: 0.001)
    }

    // MARK: - Config Persistence Round-Trip

    func testConfigStorePersistenceRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ZoneLatchTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cfgURL = tmpDir.appendingPathComponent("config.json")
        let store = ConfigStore(customURL: cfgURL)

        let custom = ZoneLayout(
            name: "Dev Triple",
            kind: .grid,
            isBuiltIn: false,
            outerMargin: 12,
            zoneSpacing: 10,
            zones: [
                ZoneDefinition(number: 1, name: "Code", rect: NormalizedRect(x: 0, y: 0, width: 0.6, height: 1)),
                ZoneDefinition(number: 2, name: "Term", rect: NormalizedRect(x: 0.6, y: 0, width: 0.4, height: 1))
            ]
        )

        store.config.dragModifier = .control
        store.config.spanModifier = .option
        store.config.upsertLayout(custom)
        store.config.setActiveLayout(custom.id, forDisplayID: "display-uuid-1")

        let reloaded = ConfigStore(customURL: cfgURL)
        XCTAssertEqual(reloaded.config.dragModifier, .control)
        XCTAssertEqual(reloaded.config.spanModifier, .option)
        XCTAssertEqual(reloaded.config.activeLayout(forDisplayID: "display-uuid-1").name, "Dev Triple")
        XCTAssertEqual(reloaded.config.activeLayout(forDisplayID: "display-uuid-1").outerMargin, 12)
    }

    // MARK: - Per-Monitor Profile Memory Across Dock/Undock & USB-C Port Changes

    func testPerMonitorMemoryAcrossDockUndockAndPortChange() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ZoneLatchDisplayMem-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cfgURL = tmpDir.appendingPathComponent("config.json")
        let store = ConfigStore(customURL: cfgURL)

        let macbookScreen = DisplayDescriptor(
            id: "uuid-builtin-macbook",
            hardwareFingerprint: "builtin-apple-display",
            displayID: 1,
            name: "Built-in Retina Display",
            frameAppKit: CGRect(x: 0, y: 0, width: 1728, height: 1117),
            visibleFrameAppKit: CGRect(x: 0, y: 50, width: 1728, height: 1030),
            isPrimary: true
        )
        let odysseyPortA = DisplayDescriptor(
            id: "uuid-odyssey-left-tb4-port",
            hardwareFingerprint: "ext-19501-29100-99182-Odyssey G95NC",
            displayID: 2,
            name: "Odyssey G95NC",
            frameAppKit: CGRect(x: 1728, y: 0, width: 7680, height: 2160),
            visibleFrameAppKit: CGRect(x: 1728, y: 0, width: 7680, height: 2135),
            isPrimary: false
        )
        let officeMonitor = DisplayDescriptor(
            id: "uuid-dell-office-4k",
            hardwareFingerprint: "ext-4268-16705-55210-DELL U2723QE",
            displayID: 3,
            name: "DELL U2723QE",
            frameAppKit: CGRect(x: 1728, y: 0, width: 3840, height: 2160),
            visibleFrameAppKit: CGRect(x: 1728, y: 0, width: 3840, height: 2135),
            isPrimary: false
        )

        // 1. At home: MacBook uses Columns (2), Odyssey G95NC uses 32:9 Cockpit
        store.config.setActiveLayout(ZoneLayout.columns2ID, for: macbookScreen)
        store.config.setActiveLayout(ZoneLayout.superUltrawideCockpitID, for: odysseyPortA)

        // 2. At office: MacBook + Dell 4K (Focus + Stack)
        store.config.setActiveLayout(ZoneLayout.focusStackID, for: officeMonitor)

        // 3. Reload from disk as if Mac rebooted while undocked (MacBook only)
        let afterReboot = ConfigStore(customURL: cfgURL)
        XCTAssertEqual(afterReboot.config.activeLayout(for: macbookScreen).id, ZoneLayout.columns2ID)

        // 4. Plug back into Office Dell -> remembers Focus + Stack
        XCTAssertEqual(afterReboot.config.activeLayout(for: officeMonitor).id, ZoneLayout.focusStackID)

        // 5. Return home & plug Odyssey G95NC into a DIFFERENT MacBook USB-C port (new CGDisplayUUID, same EDID fingerprint!)
        let odysseyPortB = DisplayDescriptor(
            id: "uuid-odyssey-right-tb4-port-NEW",
            hardwareFingerprint: "ext-19501-29100-99182-Odyssey G95NC",
            displayID: 9,
            name: "Odyssey G95NC",
            frameAppKit: CGRect(x: 0, y: 0, width: 7680, height: 2160),
            visibleFrameAppKit: CGRect(x: 0, y: 50, width: 7680, height: 2085),
            isPrimary: true
        )
        XCTAssertEqual(afterReboot.config.activeLayout(for: odysseyPortB).id, ZoneLatchCore.ZoneLayout.superUltrawideCockpitID)
    }

    // MARK: - Semantic Versioning, GitHub Release Parsing & Bundled Changelog Extraction

    func testSemanticVersionAndReleaseParsing() throws {
        XCTAssertTrue(UpdateChecker.isNewer(releaseVersion: "v1.1.0", than: "1.0.0"))
        XCTAssertTrue(UpdateChecker.isNewer(releaseVersion: "2.0.0", than: "1.9.9"))
        XCTAssertFalse(UpdateChecker.isNewer(releaseVersion: "1.0.0", than: "1.0.0"))
        XCTAssertFalse(UpdateChecker.isNewer(releaseVersion: "0.9.5", than: "1.0.0"))
        XCTAssertNil(SemanticVersion("not-a-version"))

        let sampleReleaseJSON = """
        {
          "tag_name": "v1.2.0",
          "html_url": "https://github.com/MooseMind/ZoneLatch/releases/tag/v1.2.0",
          "body": "### Added\\n- Custom ultrawide presets\\n",
          "published_at": "2026-11-30T18:00:00Z",
          "tarball_url": "https://api.github.com/repos/MooseMind/ZoneLatch/tarball/v1.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "ZoneLatch-v1.2.0.zip",
              "browser_download_url": "https://github.com/MooseMind/ZoneLatch/releases/download/v1.2.0/ZoneLatch-v1.2.0.zip"
            }
          ]
        }
        """.data(using: .utf8)!

        let parsed = UpdateChecker.parseLatestRelease(from: sampleReleaseJSON)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.version, "1.2.0")
        XCTAssertEqual(parsed?.assetName, "ZoneLatch-v1.2.0.zip")
        XCTAssertEqual(parsed?.canInstallInApp, true)
        XCTAssertEqual(parsed?.releaseNotes, "### Added\n- Custom ultrawide presets")

        // Draft releases must be ignored
        let draftJSON = """
        {
          "tag_name": "v1.3.0",
          "html_url": "https://github.com/MooseMind/ZoneLatch/releases/tag/v1.3.0",
          "draft": true,
          "prerelease": false
        }
        """.data(using: .utf8)!
        XCTAssertNil(UpdateChecker.parseLatestRelease(from: draftJSON))
    }

    func testChangelogSectionExtraction() {
        let sampleChangelog = """
        # Changelog

        ## [1.1.0] - 2026-12-05

        ### Added
        - Multi-display quick jump

        ## [1.0.0] - 2026-11-30

        ### Added
        - Initial public release of ZoneLatch
        - Shift + Drag window snapping
        """

        let v100 = UpdateChecker.extractChangelogSection(forVersion: "1.0.0", from: sampleChangelog)
        XCTAssertNotNil(v100)
        XCTAssertTrue(v100!.contains("Initial public release of ZoneLatch"))
        XCTAssertFalse(v100!.contains("Multi-display quick jump"))

        let v110 = UpdateChecker.extractChangelogSection(forVersion: "1.1.0", from: sampleChangelog)
        XCTAssertEqual(v110, "### Added\n- Multi-display quick jump")
        XCTAssertNil(UpdateChecker.extractChangelogSection(forVersion: "9.9.9", from: sampleChangelog))
    }

    // MARK: - Drag Motion Classification & Resilient Config Migration

    func testDragMotionClassification() {
        let initial = CGRect(x: 400, y: 200, width: 1200, height: 800)

        XCTAssertEqual(
            WindowDragMonitor.classifyMotion(initial: initial, current: CGRect(x: 401, y: 201, width: 1200, height: 800)),
            .stationary
        )
        XCTAssertEqual(
            WindowDragMonitor.classifyMotion(initial: initial, current: CGRect(x: 410, y: 204, width: 1200, height: 800)),
            .moved
        )
        XCTAssertEqual(
            WindowDragMonitor.classifyMotion(initial: initial, current: CGRect(x: 400, y: 200, width: 1220, height: 800)),
            .resized
        )
    }

    func testLegacyBuiltInOverridesArrayAndResilientDecode() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ZoneLatchLegacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let legacyJSON = """
        {
          "builtInOverrides": [
            "10000000-0000-0000-0000-000000000001",
            {
              "id": "10000000-0000-0000-0000-000000000001",
              "isBuiltIn": true,
              "kind": "grid",
              "name": "Priority Grid",
              "outerMargin": 0,
              "subtitle": "Customized",
              "zoneSpacing": 4,
              "zones": [
                { "name": "Left", "number": 1, "rect": { "x": 0, "y": 0, "width": 0.27, "height": 1 } },
                { "name": "Main", "number": 2, "rect": { "x": 0.27, "y": 0, "width": 0.48, "height": 1 } },
                { "name": "Right", "number": 3, "rect": { "x": 0.75, "y": 0, "width": 0.25, "height": 1 } }
              ]
            }
          ],
          "customLayouts": [
            {
              "id": "22222222-2222-2222-2222-222222222222",
              "isBuiltIn": false,
              "kind": "grid",
              "name": "My Custom Strip",
              "outerMargin": 6,
              "zoneSpacing": 6,
              "zones": [
                { "name": "A", "number": 1, "rect": { "x": 0, "y": 0, "width": 0.5, "height": 1 } },
                { "name": "B", "number": 2, "rect": { "x": 0.5, "y": 0, "width": 0.5, "height": 1 } }
              ]
            }
          ],
          "displayLayouts": {
            "disp-1": "22222222-2222-2222-2222-222222222222"
          },
          "overlayColor": "nonExistentFutureColor",
          "restoreSizeWhenDraggingOutOfZone": true
        }
        """.data(using: .utf8)!

        let cfgURL = tmpDir.appendingPathComponent("config.json")
        try legacyJSON.write(to: cfgURL)

        let store = ConfigStore(customURL: cfgURL)
        XCTAssertEqual(store.config.restoreSizeWhenDraggingOutOfZone, true)
        XCTAssertEqual(store.config.overlayColor, .oceanBlue) // Fallback for unknown enum only
        XCTAssertEqual(store.config.customLayouts.map(\.name), ["My Custom Strip"])
        XCTAssertEqual(store.config.builtInOverrides[ZoneLayout.priorityGridID]?.outerMargin, 0)
        XCTAssertEqual(store.config.builtInOverrides[ZoneLayout.priorityGridID]?.zones.first?.rect.width, 0.27)
        XCTAssertEqual(store.config.activeLayout(forDisplayID: "disp-1").name, "My Custom Strip")
    }

    func testConfigBackupRecoveryOnCorruptFile() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ZoneLatchBackup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cfgURL = tmpDir.appendingPathComponent("config.json")
        let store = ConfigStore(customURL: cfgURL)
        let custom = ZoneLayout(
            name: "Preserved Layout",
            kind: .grid,
            isBuiltIn: false,
            outerMargin: 4,
            zoneSpacing: 4,
            zones: [ZoneDefinition(number: 1, rect: NormalizedRect(x: 0, y: 0, width: 1, height: 1))]
        )
        store.config.upsertLayout(custom)
        // Trigger a second save so config.backup.json captures the valid custom layout
        store.config.restoreSizeWhenDraggingOutOfZone = true

        XCTAssertTrue(FileManager.default.fileExists(atPath: store.backupURL.path))

        // Corrupt config.json
        try "{broken".data(using: .utf8)!.write(to: cfgURL)

        let recoveredStore = ConfigStore(customURL: cfgURL)
        XCTAssertEqual(recoveredStore.config.customLayouts.map(\.name), ["Preserved Layout"])

        let files = try FileManager.default.contentsOfDirectory(atPath: tmpDir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("config.corrupt-") && $0.hasSuffix(".json") })
    }

    // MARK: - Idle Efficiency (Zero Idle Polling & Overlay Buffer Release)

    func testAccessibilityTrustPollingStopsWhenTrusted() {
        let alreadyTrusted = AccessibilityService(trustProvider: { true })
        XCTAssertTrue(alreadyTrusted.isAccessibilityTrusted)
        XCTAssertFalse(alreadyTrusted.isTrustPollingActive)

        var simulatedTrusted = false
        let svc = AccessibilityService(trustProvider: { simulatedTrusted })
        XCTAssertFalse(svc.isAccessibilityTrusted)
        XCTAssertTrue(svc.isTrustPollingActive)

        simulatedTrusted = true
        XCTAssertTrue(svc.refreshTrustStatus())
        XCTAssertTrue(svc.isAccessibilityTrusted)
        XCTAssertFalse(svc.isTrustPollingActive)

        simulatedTrusted = false
        XCTAssertFalse(svc.refreshTrustStatus())
        XCTAssertFalse(svc.isAccessibilityTrusted)
        XCTAssertTrue(svc.isTrustPollingActive)
    }

    func testOverlayIdleBufferRelease() {
        let _ = NSApplication.shared

        let controller = ZoneOverlayController()
        controller.idleBufferReleaseDelay = 0.08

        let display = DisplayDescriptor(
            id: "test-disp",
            displayID: 999,
            name: "Test Display",
            frameAppKit: CGRect(x: 0, y: 0, width: 400, height: 300),
            visibleFrameAppKit: CGRect(x: 0, y: 0, width: 400, height: 300),
            isPrimary: true
        )
        let layout = ZoneLayout.builtInTemplates.first { $0.id == ZoneLayout.columns2ID }!

        // Helper to count overlay CGWindows owned by this process at floatingWindow + 25
        let overlayLayer = Int(CGWindowLevelForKey(.floatingWindow)) + 25
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let countOverlayCGWindows: () -> Int = {
            let list = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
            return list.filter { info in
                (info[kCGWindowOwnerPID as String] as? Int32) == ownPID &&
                (info[kCGWindowLayer as String] as? Int) == overlayLayer
            }.count
        }

        controller.showZones(
            displays: [display],
            activeDisplay: display,
            layoutForDisplay: { _ in layout },
            highlightedZones: Array(layout.zones.prefix(1)),
            themeColor: .oceanBlue,
            opacity: 0.9,
            showDimensions: true
        )
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        XCTAssertEqual(controller.activePanelCount, 1)
        XCTAssertGreaterThanOrEqual(countOverlayCGWindows(), 1)

        controller.hideZones()
        XCTAssertEqual(controller.activePanelCount, 1)

        // Rapid re-show before the idle grace period must cancel panel teardown
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        controller.showZones(
            displays: [display],
            activeDisplay: display,
            layoutForDisplay: { _ in layout },
            highlightedZones: [],
            themeColor: .oceanBlue,
            opacity: 0.9,
            showDimensions: true
        )
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        XCTAssertEqual(controller.activePanelCount, 1)

        // Staying hidden past idleBufferReleaseDelay — even across redundant mouse-up hideZones() calls —
        // must still cleanly tear down the backing panels and WindowServer CGWindow
        controller.hideZones()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        controller.hideZones()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        controller.hideZones()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        XCTAssertEqual(controller.activePanelCount, 0)
        _ = NSApp.nextEvent(
            matching: .any,
            until: Date().addingTimeInterval(0.05),
            inMode: .default,
            dequeue: true
        )
        XCTAssertEqual(countOverlayCGWindows(), 0)
    }
}

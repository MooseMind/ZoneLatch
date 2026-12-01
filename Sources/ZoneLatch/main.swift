import AppKit
import Foundation
import ZoneLatchCore

let args = Array(CommandLine.arguments.dropFirst())

func printHelp() {
    print("""
    ZoneLatch — FancyZones-style Custom Window Manager for macOS

    Usage:
      ZoneLatch                        Launch menu bar daemon
      ZoneLatch --status               Show permission, displays, and active layouts
      ZoneLatch --list-layouts         List all built-in and custom zone layouts
      ZoneLatch --set-layout <name>    Set active layout on primary/all displays by name
      ZoneLatch --snap-zone <1-9>      Snap focused window into zone number
      ZoneLatch --maximize             Maximize focused window to usable workspace
      ZoneLatch --restore              Restore focused window's pre-snap frame
      ZoneLatch --capture-scene <name> Save current open window arrangement as a Scene
      ZoneLatch --restore-scene <name> Restore windows from a saved Scene
      ZoneLatch --check-updates        Check GitHub Releases for a newer version
      ZoneLatch --enable-login-item    Register ZoneLatch to launch at login
      ZoneLatch --unregister-login-item Unregister ZoneLatch from launch at login
      ZoneLatch --help                 Show this help message
    """)
}

if let first = args.first {
    switch first {
    case "--help", "-h":
        printHelp()
        exit(0)

    case "--status":
        let trusted = AccessibilityService.shared.refreshTrustStatus()
        let cfg = ConfigStore.shared.config
        let displays = ScreenGeometry.currentDisplays()
        print("ZoneLatch v\(UpdateChecker.currentAppVersion())")
        print("  Enabled:               \(cfg.isEnabled)")
        print("  Accessibility Trusted: \(trusted)")
        print("  Drag Modifier:         \(cfg.dragModifier.title)")
        print("  Multi-Zone Span:       \(cfg.spanModifier.title)")
        print("  Global Hotkeys:        \(cfg.enableGlobalHotkeys ? cfg.hotkeyChord.symbolPrefix : "Disabled")")
        print("  Config File:           \(ConfigStore.shared.configURL.path)")
        print("  Connected Displays (\(displays.count)):")
        let connectedIDs = Set(displays.map(\.id))
        let connectedFingerprints = Set(displays.map(\.hardwareFingerprint))
        for disp in displays {
            let active = cfg.activeLayout(for: disp)
            print("    - \(disp.name) [\(disp.resolutionSummary)] -> \(active.name) (\(active.zones.count) zones)")
        }
        let offline = cfg.rememberedDisplays.values.filter {
            !connectedIDs.contains($0.id) && !connectedFingerprints.contains($0.hardwareFingerprint)
        }
        if !offline.isEmpty {
            print("  Remembered Offline Displays (\(offline.count)):")
            for item in offline {
                let active = cfg.activeLayout(forDisplayID: item.id)
                print("    - \(item.name) [\(item.lastResolution), offline] -> \(active.name) (\(active.zones.count) zones)")
            }
        }
        exit(0)

    case "--list-layouts":
        let cfg = ConfigStore.shared.config
        for layout in cfg.allLayouts {
            let tag = layout.isBuiltIn ? "built-in" : "custom"
            print("- \(layout.name) [\(layout.kind.rawValue), \(layout.zones.count) zones, \(tag)]")
        }
        exit(0)

    case "--set-layout":
        guard args.count >= 2 else {
            fputs("Error: --set-layout requires a layout name.\n", stderr)
            exit(1)
        }
        let query = args.dropFirst().joined(separator: " ")
        let cfgStore = ConfigStore.shared
        guard let matched = cfgStore.config.allLayouts.first(where: {
            $0.name.localizedCaseInsensitiveCompare(query) == .orderedSame ||
            $0.name.localizedCaseInsensitiveContains(query)
        }) else {
            fputs("Error: No layout matching '\(query)'. Run --list-layouts to inspect options.\n", stderr)
            exit(1)
        }
        for disp in ScreenGeometry.currentDisplays() {
            cfgStore.config.setActiveLayout(matched.id, for: disp)
        }
        cfgStore.config.setActiveLayout(matched.id, forDisplayID: nil)
        print("Active layout set to '\(matched.name)'.")
        exit(0)

    case "--snap-zone":
        guard args.count >= 2, let num = Int(args[1]), (1...9).contains(num) else {
            fputs("Error: --snap-zone requires a zone number 1-9.\n", stderr)
            exit(1)
        }
        let ok = ZoneLatchCoordinator.shared.snapFocusedWindow(toZoneNumber: num)
        exit(ok ? 0 : 1)

    case "--maximize":
        let ok = ZoneLatchCoordinator.shared.maximizeFocusedWindow()
        exit(ok ? 0 : 1)

    case "--restore":
        let ok = ZoneLatchCoordinator.shared.restoreOrCenterFocusedWindow()
        exit(ok ? 0 : 1)

    case "--capture-scene":
        guard args.count >= 2 else {
            fputs("Error: --capture-scene requires a scene name.\n", stderr)
            exit(1)
        }
        let name = args.dropFirst().joined(separator: " ")
        let scene = AccessibilityService.shared.captureWorkspaceScene(
            name: name,
            displays: ScreenGeometry.currentDisplays(),
            excludedBundleIDs: Set(ConfigStore.shared.config.excludedBundleIDs)
        )
        ConfigStore.shared.config.scenes.insert(scene, at: 0)
        print("Captured scene '\(scene.name)' with \(scene.entries.count) windows.")
        exit(0)

    case "--restore-scene":
        guard args.count >= 2 else {
            fputs("Error: --restore-scene requires a scene name.\n", stderr)
            exit(1)
        }
        let query = args.dropFirst().joined(separator: " ")
        guard let scene = ConfigStore.shared.config.scenes.first(where: {
            $0.name.localizedCaseInsensitiveCompare(query) == .orderedSame ||
            $0.name.localizedCaseInsensitiveContains(query)
        }) else {
            fputs("Error: No saved scene matching '\(query)'.\n", stderr)
            exit(1)
        }
        let restored = AccessibilityService.shared.restoreWorkspaceScene(
            scene,
            displays: ScreenGeometry.currentDisplays(),
            launchMissingApps: true
        )
        print("Restored \(restored) window(s) for scene '\(scene.name)'.")
        exit(0)

    case "--check-updates":
        let sema = DispatchSemaphore(value: 0)
        var exitCode: Int32 = 0
        Task {
            let current = UpdateChecker.currentAppVersion()
            let outcome = await UpdateChecker.checkLatestRelease(currentVersion: current)
            switch outcome {
            case .updateAvailable(let release):
                print("Update available: ZoneLatch v\(release.version) (current: v\(current))")
                print("  Release URL: \(release.releaseURL.absoluteString)")
            case .upToDate(let ver):
                print("ZoneLatch is up to date (v\(ver)).")
            case .noReleasesPublished:
                print("No GitHub Releases published yet (running v\(current)).")
            case .failed(let err):
                fputs("Update check failed: \(err)\n", stderr)
                exitCode = 1
            }
            sema.signal()
        }
        sema.wait()
        exit(exitCode)

    case "--enable-login-item":
        LaunchAtLoginManager.shared.setEnabled(true)
        // Continue into normal app launch when invoked by install.sh `open -n ZoneLatch.app --args --enable-login-item`

    case "--unregister-login-item":
        LaunchAtLoginManager.shared.setEnabled(false)
        exit(0)

    default:
        break
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()

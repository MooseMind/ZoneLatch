<p align="center">
  <img src="docs/screenshots/icon.png" alt="ZoneLatch icon" width="96" />
</p>

<h1 align="center">ZoneLatch</h1>

<p align="center">
  A lightweight, zero-dependency macOS menu bar window manager that brings Microsoft PowerToys <strong>FancyZones</strong> to the Mac—custom grid &amp; canvas zones, <code>⇧ + Drag</code> snapping, multi-zone spanning, and port-independent per-monitor memory.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-blue" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/language-Swift-orange" alt="Swift" />
  <img src="https://img.shields.io/badge/dependencies-zero-brightgreen" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/license-MIT-lightgrey" alt="MIT License" />
</p>

---

## Screenshots

<p align="center">
  <img src="docs/screenshots/overlay-preview.png" alt="ZoneLatch Shift+Drag & Multi-Zone Span Overlay" width="760" />
</p>

<p align="center">
  <img src="docs/screenshots/popover.png" alt="ZoneLatch Menu Bar Popover" width="360" />
</p>

<details>
<summary><strong>Interactive Grid &amp; Canvas Visual Layout Editor</strong></summary>
<br />
<p align="center">
  <img src="docs/screenshots/layout-editor.png" alt="ZoneLatch Visual Layout Editor" width="820" />
</p>
</details>

---

## Why ZoneLatch?

macOS's built-in window tiling (`⌥ + Drag` and edge-drag halves/quarters) breaks down quickly for anyone coming from **Windows PowerToys FancyZones** or working on high-resolution and ultrawide monitors:

- **50/50 splits waste ultrawide displays:** On 27"–32" 4K, 21:9 ultrawide, and 32:9 Dual-4K (`7680×2160`) monitors, a 2-column split leaves windows unreadably wide, with no native way to define a `25% / 50% / 25%` Priority Grid, 4-column strips, or asymmetric stacked sidebars.
- **No multi-zone spanning:** Native tiling forces rigid presets rather than letting you hold a modifier mid-drag to span an IDE or timeline across Zones `1 + 2` on the fly.
- **Modifier collisions & false triggers:** Naive drag listeners either clash with macOS's `Option`-drag behavior or flash overlays whenever you `Shift`-select text or resize a window corner.
- **Forgotten layouts across USB-C ports:** On Apple Silicon Macs, `CGDisplayUUID` can change when you plug the *same* external monitor into a different Thunderbolt port or dock, resetting per-display layouts.

ZoneLatch solves all of these natively using Apple's `AppKit`, `ApplicationServices` (`AXUIElement`), `CoreGraphics`, `Carbon`, and `ServiceManagement` frameworks—zero third-party dependencies, zero Input Monitoring keylogger prompts, and ~0% idle CPU.

---

## Common Use Cases

- **32:9 & 21:9 Ultrawide Cockpits:** Run a centered `50%` primary editor flanked by `25%` stacked reference/terminal/chat wings (`32:9 Cockpit`, `Priority Grid`, `Columns (4)`, or custom splits), and hold `⇧ + ⌃` anytime you want a window to span two adjacent zones.
- **MacBook Multi-Monitor Docking:** Keep `Columns (2)` on your MacBook's built-in Retina display, `32:9 Cockpit` on your home ultrawide, and `Focus + Stack` on an office 4K monitor. ZoneLatch remembers every monitor independently—even if you plug into a different USB-C port—and lets you edit offline displays anytime in **Settings → Displays**.
- **Hybrid Mouse + Keyboard Window Management:** Use `⇧ + Drag` with the mouse when arranging interactively, or throw the focused window directly into Zones `1–9` (`⌃⌥1` … `⌃⌥9`), cycle zones (`⌃⌥←/→`), hop displays (`⌃⌥Tab`), and restore pre-snap dimensions (`⌃⌥↓`) without leaving the keyboard.

---

## Features

- **Authentic `⇧ + Drag` Activation (Customizable):** Hold `⇧` while dragging any window title bar (configurable to `⌃`, `⌥`, `⌘`, or automatic on every window drag) to reveal translucent desktop zones and snap on mouse release.
- **Smart Window-Drag Disambiguation:** Compares live `kAXPositionAttribute` translation against `kAXSizeAttribute` invariance on drag start—`⇧`-selecting text, marquee-dragging icons, panning canvases, or resizing window edges/corners **never** falsely triggers the overlay, while browser tab tear-offs are automatically detected mid-drag.
- **Multi-Zone Spanning & Seam-Hover Spanning:**
  - Hold `⇧ + ⌃` mid-drag to lock an anchor zone and span across any contiguous range of zones.
  - Or hover directly on the **shared seam** between two adjacent grid zones to span both automatically with one hand.
- **Mid-Drag Power Controls:**
  - **Scroll wheel** while holding `⇧` mid-drag cycles through your layouts live on the hovered monitor.
  - **Right-click** mid-drag toggles zone snapping on/off (matching FancyZones' non-primary mouse button behavior).
- **Interactive Grid & Canvas Layout Editor (`⌃⌥\``):**
  - **11 Built-In Templates:** `Priority Grid` (25/50/25), `Columns (2)`, `Columns (3)`, `Columns (4)`, `32:9 Cockpit` (5 zones), `Focus + Stack` (65/35×2), `Grid (2×2)`, `Grid (3×2)`, `Rows (2)`, `Ultrawide Studio` (4 zones), and `Canvas Focus`.
  - **Grid Mode:** Click inside any zone to split vertically or horizontally (hold `⇧` to flip split axis live), drag internal seams to resize neighboring zones in lockstep, or `⇧`-click 2+ zones to **Merge**.
  - **Canvas Mode:** Add freeform floating zones, drag to reposition, drag corner handles to resize, and overlap zones freely.
  - **Custom Margins & Gutters:** Adjust **Outer Margin** and interior **Zone Gap** (`0–32 pt`) per layout; spanned multi-zone windows seamlessly absorb interior gutters without losing pixels.
- **Reliable Cross-Display `AXUIElement` Snapping:** Uses the 3-step `Size → Position → Size` sequence across mixed-DPI/multi-monitor coordinate spaces, temporarily clears `AXEnhancedUserInterface` when needed so Chromium/Electron apps snap accurately, and remembers each window's pre-snap frame for 1-key restoration (`⌃⌥↓`).
- **Port-Independent Per-Monitor Memory:** Pairs `CGDisplayCreateUUIDFromDisplayID` with an EDID hardware fingerprint (`VendorID + ModelID + SerialNumber + DisplayName`, plus `builtin-apple-display` for MacBook screens) and provides a **Settings → Displays** tab for both connected and remembered offline monitors.
- **Workspace Scenes:** Capture snapshots of your open multi-app window arrangement and restore windows back into their saved positions in one click (optionally launching missing apps).
- **Hybrid 1-Click In-App Updater & Changelog:** Checks GitHub Releases automatically, displays bundled `CHANGELOG.md` **What's New** notes after upgrades, and installs `.app.zip` releases in place (re-signing locally with your `Apple Development` certificate when present so macOS Accessibility permissions persist across updates) with a source-tarball build fallback.

---

## Quick Start

### Requirements
- macOS 13 (Ventura) or newer
- Xcode Command Line Tools (`xcode-select --install`) if building from source

### Option 1: Build & Install from Source
```bash
git clone https://github.com/MooseMind/ZoneLatch.git
cd ZoneLatch
bash scripts/install.sh
```

`install.sh` compiles the release binary, generates `AppIcon.icns`, bundles and signs `~/Applications/ZoneLatch.app` (using your local `Apple Development` identity if available, or ad-hoc signing otherwise), registers it with LaunchServices, and launches it in the menu bar.

### Option 2: Download Prebuilt Release
Download the latest `ZoneLatch-vX.Y.Z.zip` from [**GitHub Releases**](https://github.com/MooseMind/ZoneLatch/releases), extract `ZoneLatch.app` to `~/Applications` or `/Applications`, and open it.

### First-Time Accessibility Setup
1. On first launch, ZoneLatch opens its menu bar popover automatically—click **Grant Accessibility Access…**.
2. Enable **ZoneLatch** in **System Settings → Privacy & Security → Accessibility**.
3. Drag any window while holding **`⇧`** to snap it into a zone, or click **Layout Editor…** (`⌃⌥\``) to customize your zones.

---

## Controls & Keyboard Shortcuts

### Mouse Drag Interactions
| Gesture | Action |
| --- | --- |
| **Drag Window + Hold `⇧`** | Reveal zones on the hovered display and snap window on drop |
| **Drag Window + Hold `⇧ + ⌃`** | Span window across multiple zones from anchor zone to cursor |
| **Hover Shared Zone Seam (with `⇧`)** | Automatically highlight & span the two adjacent zones |
| **Scroll Wheel (while holding `⇧` mid-drag)** | Cycle active zone layout live on the current monitor |
| **Right-Click (while dragging)** | Toggle zone activation on/off without holding modifier |

### Global Keyboard Shortcuts *(Default chord: `⌃⌥`, customizable in Settings)*
| Shortcut | Action |
| --- | --- |
| `⌃⌥ 1` … `⌃⌥ 9` | Snap focused window directly into Zone `1–9` |
| `⌃⌥ →` / `⌃⌥ ←` | Cycle focused window to Next / Previous zone |
| `⌃⌥ ↑` | Maximize focused window to usable screen workspace |
| `⌃⌥ ↓` | Restore window's original pre-snap size & position |
| `⌃⌥ Tab` | Move focused window to Zone 1 on the next connected display |
| `⌃⌥ \`` | Toggle the Visual Layout Editor |
| `⌃⌥ \` | Cycle active layout on the display under the cursor |

---

## CLI Usage

The `ZoneLatch` binary inside the app bundle doubles as a scriptable CLI for Raycast, Alfred, Apple Shortcuts, or terminal workflows:

```bash
# Inspect Accessibility status, connected & offline displays, and active layouts
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --status

# List all built-in and custom layouts
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --list-layouts

# Switch active layout by name
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --set-layout "32:9 Cockpit"

# Snap focused window to Zone 2, maximize, or restore pre-snap size
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --snap-zone 2
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --maximize
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --restore

# Save and restore Workspace Scenes
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --capture-scene "Morning Dev"
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --restore-scene "Morning Dev"

# Check GitHub Releases for updates
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --check-updates
```

Or via `make` from the repository directory:
```bash
make test          # Run XCTest suite
make install       # Build release .app, sign, install to ~/Applications, and launch
make status        # Print live display & layout status
make list-layouts  # Print all available zone layouts
make package       # Build distributable dist/ZoneLatch-vX.Y.Z.zip archive
make logs          # Tail ~/Library/Logs/ZoneLatch.log
make uninstall     # Unregister Login Item and remove ~/Applications/ZoneLatch.app
```

---

## Configuration

All settings, custom layouts, per-display profiles, and Workspace Scenes are stored as clean, human-readable JSON at `~/Library/Application Support/ZoneLatch/config.json`, and logs rotate automatically at 2 MB at `~/Library/Logs/ZoneLatch.log`.

<details>
<summary><strong>Example <code>config.json</code></strong></summary>

```json
{
  "builtInOverrides": {},
  "customLayouts": [],
  "defaultLayoutID": "10000000-0000-0000-0000-000000000001",
  "displayLayouts": {
    "builtin-uuid": "10000000-0000-0000-0000-000000000002",
    "ultrawide-uuid": "10000000-0000-0000-0000-000000000011"
  },
  "dragModifier": "shift",
  "enableGlobalHotkeys": true,
  "enableZoneBorderSpanning": true,
  "excludedBundleIDs": [
    "com.apple.Spotlight",
    "com.apple.controlcenter",
    "com.apple.notificationcenterui"
  ],
  "hotkeyChord": "ctrlOption",
  "isEnabled": true,
  "overlayColor": "oceanBlue",
  "overlayOpacity": 0.9,
  "rememberedDisplays": {
    "ultrawide-uuid": {
      "hardwareFingerprint": "ext-19501-29100-0-Ultrawide Display",
      "id": "ultrawide-uuid",
      "lastResolution": "5120×2160",
      "lastSeenAt": "2026-11-30T18:00:00Z",
      "layoutID": "10000000-0000-0000-0000-000000000011",
      "name": "Ultrawide Display"
    }
  },
  "restoreSizeWhenDraggingOutOfZone": false,
  "rightClickTogglesZonesWhileDragging": true,
  "scenes": [],
  "scrollWheelCyclesLayoutsWhileDragging": true,
  "showZoneDimensionsOnHover": true,
  "spanModifier": "control",
  "version": 1
}
```

</details>

---

## Architecture

| Component | Purpose |
| --- | --- |
| [`ScreenGeometry`](Sources/ZoneLatchCore/Models/ScreenGeometry.swift) | Multi-monitor AppKit ↔ CoreGraphics/Quartz coordinate conversion, EDID hardware display fingerprinting, and outer-margin / interior-gutter pixel geometry |
| [`ZoneLayout`](Sources/ZoneLatchCore/Models/ZoneLayout.swift) | Normalized Grid & Canvas zone models, 11 built-in templates, single/span/border-seam hit testing, and pure split/merge/seam-move operations |
| [`Config`](Sources/ZoneLatchCore/Models/Config.swift) | Atomic JSON persistence (`ConfigStore`), per-display UUID + EDID profile resolution, modifier & theme preferences, and Workspace Scene storage |
| [`AccessibilityService`](Sources/ZoneLatchCore/Services/AccessibilityService.swift) | Two-tier `AXUIElement` + `CGWindowList` window discovery, `Size → Position → Size` cross-display snapping, `AXEnhancedUserInterface` handling, pre-snap frame history, and Scene capture/restore |
| [`WindowDragMonitor`](Sources/ZoneLatchCore/Services/WindowDragMonitor.swift) | Passive global mouse/modifier/scroll state machine disambiguating true window moves from text selection and edge resizing |
| [`ZoneOverlayController`](Sources/ZoneLatchCore/UI/ZoneOverlayController.swift) | Non-activating, click-through per-display AppKit overlay panels rendering translucent zones, span previews, and live dimension HUD pills |
| [`GlobalHotkeyManager`](Sources/ZoneLatchCore/Services/GlobalHotkeyManager.swift) | Permission-free system-wide `Carbon` `RegisterEventHotKey` dispatcher (`⌃⌥1–9`, arrows, `Tab`, `` ` ``, `\`) |
| [`LayoutEditorWindow`](Sources/ZoneLatchCore/UI/LayoutEditorWindow.swift) | Proportional interactive Grid (split/merge/seam-drag) and Canvas (freeform move/resize) layout editor |
| [`UpdateChecker`](Sources/ZoneLatchCore/Services/UpdateChecker.swift) | GitHub Releases API checker, bundled `CHANGELOG.md` **What's New** parser, and hybrid `.app.zip` / source-tarball 1-click updater |

---

## License

[MIT](LICENSE)

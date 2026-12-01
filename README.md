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
  <img src="docs/screenshots/overlay-preview.png" alt="ZoneLatch Shift+Drag and Multi-Zone Span Overlay" width="780" />
</p>

<p align="center">
  <img src="docs/screenshots/popover.png" alt="ZoneLatch Menu Bar Popover" width="380" />
</p>

<details>
<summary><strong>Visual Layout Editor &amp; Settings Screenshots</strong></summary>
<br />
<p align="center">
  <img src="docs/screenshots/layout-editor.png" alt="ZoneLatch Interactive Grid and Canvas Layout Editor" width="800" />
</p>
<p align="center">
  <img src="docs/screenshots/settings-displays.png" alt="Per-Monitor Profile Memory — Connected and Remembered Offline Displays" width="600" />
</p>
<p align="center">
  <img src="docs/screenshots/settings-dragging.png" alt="Shift+Drag Activation and Multi-Zone Span Options" width="600" />
</p>
<p align="center">
  <img src="docs/screenshots/settings-system.png" alt="Appearance, Accessibility, In-App Updates, and Diagnostics" width="600" />
</p>
</details>

---

## Why ZoneLatch?

macOS's built-in window tiling (`⌥ + Drag` and edge-drag halves/quarters) and basic split utilities leave major workflow paper cuts for anyone coming from **Windows PowerToys FancyZones** or working across high-resolution and ultrawide monitors:

- **50/50 splits waste wide displays:** On 27"–32" 4K, 21:9 ultrawide, and 32:9 Dual-4K monitors, half-screen snapping creates overly wide windows, with no native way to define a `25% / 50% / 25%` Priority Grid, 4-column strips, or asymmetric stacked sidebars with consistent gutters.
- **No on-the-fly multi-zone spanning:** Native tiling locks you into static presets—you cannot hold a modifier mid-drag (`⇧ + ⌃`) to span a code editor, timeline, or diff across Zones `1 + 2` while keeping Zone `3` intact.
- **Modifier collisions & false drag triggers:** Naive window snappers clash with macOS's `Option`-drag conventions or flash overlays whenever you `Shift`-select text, marquee-drag files, or resize a window corner.
- **Forgotten layouts across Thunderbolt / USB-C ports:** On Apple Silicon Macs, `CGDisplayUUID` can change when you plug the *same* external monitor into a different port or dock—silently discarding your per-monitor window layout.
- **No visual Grid + Canvas designer:** Adjusting exact column ratios, splitting/merging cells, or placing overlapping Canvas workspaces shouldn't require editing raw JSON or memorizing dozens of shortcuts.

ZoneLatch solves these natively using Apple's `AppKit`, `ApplicationServices` (`AXUIElement`), `CoreGraphics`, `Carbon`, and `ServiceManagement` frameworks—zero third-party dependencies, zero Input Monitoring keylogger prompts, and ~0% idle CPU.

### macOS Native Tiling vs. ZoneLatch

| Capability | macOS Native Tiling | ZoneLatch |
| --- | --- | --- |
| Custom arbitrary Grids & asymmetric zones | Halves & quarters only | **11 templates + interactive split / seam-drag / merge** |
| Overlapping Canvas zones | No | **Full Canvas mode (move, resize, overlap freely)** |
| `⇧ + Drag` FancyZones workflow | Uses `⌥ + Drag` / edge hover | **Customizable (`⇧`, `⌃`, `⌥`, `⌘`, or every drag)** |
| Multi-zone spanning mid-drag | No | **`⇧ + ⌃` anchor span + optional shared-seam hover** |
| Per-monitor layout memory across ports | No | **UUID + EDID hardware fingerprint (`Vendor/Model/Serial`)** |
| Global keyboard zone shortcuts & Scenes | Basic tiling shortcuts | **`⌃⌥1–9`, arrows, `Tab`, Layout Editor, & Workspace Scenes** |

---

## Common Use Cases

- **32:9 & 21:9 Ultrawide Cockpits:** Keep a centered `50%` primary IDE or document flanked by `25%` stacked terminal, browser, or chat wings (`32:9 Cockpit`, `Priority Grid`, `Columns (4)`), and hold `⇧ + ⌃` anytime you want a window to temporarily span Zones `1 + 2` or `2 + 3`.
- **MacBook Multi-Monitor Docking:** Assign `Columns (2)` to your MacBook's built-in Retina display, `32:9 Cockpit` to your home ultrawide, and `Focus + Stack` to an office 4K monitor. ZoneLatch remembers every monitor independently—even across different USB-C ports—and lets you manage offline displays anytime in **Settings → Displays**.
- **Hybrid Mouse + Keyboard Workflows:** Use `⇧ + Drag` when arranging visually, or snap focused windows directly into Zones `1–9` (`⌃⌥1` … `⌃⌥9`), cycle zones (`⌃⌥←/→`), throw windows across monitors (`⌃⌥Tab`), and restore original window dimensions (`⌃⌥↓`) without touching the mouse.

---

## Features

- **Authentic `⇧ + Drag` Activation (Customizable):** Start dragging any window title bar and hold `⇧` (configurable to `⌃`, `⌥`, `⌘`, or automatic on every drag) to light up your custom desktop zones and snap cleanly on release.
- **Smart Window-Drag Disambiguation:** Compares live `kAXPositionAttribute` movement against `kAXSizeAttribute` invariance—`⇧`-selecting text, marquee-dragging icons, or resizing window corners **never** falsely triggers the overlay, while torn-off browser tabs are automatically re-acquired mid-drag.
- **Multi-Zone Spanning & Border-Seam Spanning:** Hold `⇧ + ⌃` mid-drag to lock an anchor zone and span any contiguous region of zones, or hover directly over the shared seam between two adjacent grid zones to span both automatically.
- **Mid-Drag Layout Cycling & Right-Click Toggle:** Scroll the mouse wheel while holding `⇧` mid-drag to cycle layouts live on the hovered display, or right-click mid-drag to toggle zone snapping on/off.
- **Interactive Grid & Canvas Layout Editor (`⌃⌥\``):**
  - **11 Built-In Templates:** `Priority Grid`, `Columns (2)`, `Columns (3)`, `Columns (4)`, `32:9 Cockpit`, `Focus + Stack`, `Grid (2×2)`, `Grid (3×2)`, `Rows (2)`, `Ultrawide Studio`, and `Canvas Focus`.
  - **Grid Mode:** Click inside any zone to split vertically or horizontally (hold `⇧` to flip axis), drag internal dividers to resize adjacent zones in lockstep, or `⇧`-click 2+ zones to **Merge**.
  - **Canvas Mode:** Create freeform overlapping zones, drag to move, and drag corner handles to resize.
  - **Per-Layout Margins & Gutters:** Adjust **Outer Margin** and interior **Zone Gap** (`0–32 pt`); spanned windows seamlessly absorb interior gaps without losing pixels.
- **Reliable Cross-Display `AXUIElement` Snapping:** Applies the 3-step `Size → Position → Size` sequence across mixed-DPI multi-display spaces, temporarily clears `AXEnhancedUserInterface` when needed so Electron/Chromium apps obey exact frames, and saves each window's pre-snap frame for 1-key restoration (`⌃⌥↓`).
- **Port-Independent Per-Monitor Memory:** Combines CoreGraphics Display UUIDs with EDID hardware fingerprints (`VendorID + ModelID + SerialNumber + DisplayName`, plus `builtin-apple-display` for MacBook screens) with a dedicated **Settings → Displays** tab for connected and disconnected displays.
- **Workspace Scenes:** Snapshot open multi-app window arrangements and restore windows back into their saved positions in one click (optionally launching closed apps).
- **Hybrid 1-Click In-App Updater & Changelog:** Checks GitHub Releases automatically, surfaces bundled `CHANGELOG.md` **What's New** notes after upgrades, and installs `.app.zip` releases in place (re-signing locally with your `Apple Development` cert when available to preserve macOS Accessibility permissions) with a source-tarball fallback.

---

## Quick Start

### Requirements
- macOS 13 (Ventura) or newer
- Xcode Command Line Tools (`xcode-select --install`) if building from source

### Option 1: Download Prebuilt Release
1. Download `ZoneLatch-v1.0.0.zip` from [**GitHub Releases**](https://github.com/MooseMind/ZoneLatch/releases).
2. Extract `ZoneLatch.app` into `~/Applications` (or `/Applications`) and launch it.

### Option 2: Build & Install from Source
```bash
git clone https://github.com/MooseMind/ZoneLatch.git
cd ZoneLatch
bash scripts/install.sh
```

`install.sh` compiles the release binary, generates `AppIcon.icns`, bundles and signs `~/Applications/ZoneLatch.app`, registers it with LaunchServices, and launches it in the menu bar.

### First-Time Accessibility Setup
1. Click the **ZoneLatch** icon in the menu bar (the popover opens automatically on first launch if Accessibility is not yet granted) and click **Grant Accessibility Access…**.
2. Enable **ZoneLatch** in **System Settings → Privacy & Security → Accessibility**.
3. Drag any window while holding **`⇧`** to snap it into a zone, or press **`⌃⌥\``** to open the Visual Layout Editor.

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

The bundled `ZoneLatch` binary also supports terminal inspection, scripting, Raycast/Alfred workflows, and update checks:

```bash
# Inspect Accessibility permission, connected & offline displays, and active layouts
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --status

# List all built-in and custom layouts
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --list-layouts

# Switch active layout on connected displays by name
~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --set-layout "32:9 Cockpit"

# Snap focused window to Zone 2, maximize, or restore pre-snap frame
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
make test          # Run unit test suite
make install       # Build release .app, sign, and launch
make status        # Print live display & layout status
make list-layouts  # Print all available zone layouts
make package       # Build distributable dist/ZoneLatch-vX.Y.Z.zip archive
make logs          # Tail ~/Library/Logs/ZoneLatch.log
make uninstall     # Unregister Login Item and remove ~/Applications/ZoneLatch.app
```

---

## Configuration

Settings, custom layouts, per-display profiles, and Workspace Scenes are stored as human-editable JSON at `~/Library/Application Support/ZoneLatch/config.json`, and logs rotate automatically at 2 MB at `~/Library/Logs/ZoneLatch.log`.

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
      "hardwareFingerprint": "ext-19501-29100-0-Ultrawide 32:9",
      "id": "ultrawide-uuid",
      "lastResolution": "5120×2160",
      "lastSeenAt": "2026-11-30T18:00:00Z",
      "layoutID": "10000000-0000-0000-0000-000000000011",
      "name": "Ultrawide 32:9"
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

## In-App Updates & Changelog

ZoneLatch includes a zero-dependency GitHub Releases updater modeled for macOS `.app` bundles:

- **Automatic & On-Demand Checks:** Checks `MooseMind/ZoneLatch` releases silently (6-hour cooldown) and shows a `vX.Y.Z` update badge in the menu bar popover, or manually via **Settings → System & Updates → Check Now**.
- **1-Click In-Place Upgrade:** Downloads the latest `ZoneLatch-vX.Y.Z.zip` release asset, removes any quarantine flag, re-signs with your local `Apple Development` identity if present (preserving macOS Accessibility permissions across updates), swaps the `.app` atomically, and relaunches—falling back to building from the release source tarball if no zip asset is attached.
- **Bundled `CHANGELOG.md` & What's New:** Automatically opens a **What's New** summary on first launch after updating and remains accessible anytime via **Settings → System & Updates → What's New**.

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

# Changelog

All notable changes to ZoneLatch are documented in this file.

## [1.0.3] - 2026-11-30

### Fixed
- **Reliable Idle Overlay Surface Teardown:** Fixed a bug where normal mouse clicks shortly after snapping a window sent a redundant `hideZones()` call that invalidated the pending 3-second idle-release timer, preventing hidden overlay `NSPanel` WindowServer `IOSurface` buffers from being freed.

## [1.0.2] - 2026-11-30

### Improved
- **Zero Idle Background Timers & Wakeups:** `AccessibilityService` now automatically stops its `1.5s` permission-check timer as soon as Accessibility access is granted (only polling when permission is missing or revoked), eliminating periodic idle wakeups for better battery life.
- **Automatic Overlay Backing-Buffer Release:** `ZoneOverlayController` now releases hidden full-screen overlay `NSPanel` surfaces after a short 3-second idle grace period (keeping consecutive drags instant while cutting idle memory usage dramatically on 4K/5K and 32:9 ultrawide displays).

## [1.0.1] - 2026-11-30

### Fixed
- **Mid-Drag Shift Activation Now Works Anytime:** Pressing `⇧` *after* grabbing and moving a window now reliably reveals the zone overlay immediately. `WindowDragMonitor` now polls live hardware modifier flags via `CGEventSource.flagsState(.combinedSessionState)` with a 60Hz active-drag-only heartbeat (`0%` idle CPU) and checks fast Quartz compositor bounds (`CGWindowListCopyWindowInfo(.optionIncludingWindow)`), bypassing macOS WindowServer's stale `NSEvent` modifier snapshots and suppressed global `.flagsChanged` events during native titlebar drags.
- **No Premature Drag Cancellation on Ultrawide Displays:** Removed the aggressive `130 pt` cursor-distance abort on fast flicks across wide monitors before window movement is confirmed.
- **Preserved Settings, Custom Layouts & Login Item Across Updates:**
  - Replaced all-or-nothing `config.json` decoding with fault-tolerant field-level decoding (`decodeIfPresent` + safe per-field fallbacks) and dual decoding for both legacy array-encoded `builtInOverrides` and JSON object format.
  - Added rolling `config.backup.json` snapshots before every write, `config.pre-update.backup.json` snapshots in `scripts/install.sh`, and automatic backup recovery (saving unreadable files to `config.corrupt-<timestamp>.json` instead of silently overwriting user settings).
  - Avoided unnecessary `config.json` rewrites on startup when display metadata hasn't changed, and persisted `launchAtLogin` so Login Item registration survives app bundle replacements.

### Improved
- **Custom Layouts Shown First in Menu Bar Popover:** User-created custom layouts now appear at the top of the menu bar popover grid ahead of built-in templates.

## [1.0.0] - 2026-11-30

### Added
- **Shift + Drag Window Snapping (FancyZones Workflow):** Hold `⇧` (or a customizable modifier: `⌃`, `⌥`, `⌘`, or drag-without-modifier) while dragging any window title bar to reveal custom desktop zones and snap windows cleanly on release.
- **Smart Drag Disambiguation:** Validates true window frame translation (`kAXPositionAttribute` movement with constant `kAXSizeAttribute`) so `⇧`-selecting text, marquee-dragging files, or resizing window corners never triggers the zone overlay, while still detecting torn-off browser tabs.
- **Multi-Zone Spanning & Seam-Hover Spanning:** Hold `⇧ + ⌃` mid-drag to span from an anchor zone across multiple zones, or hover directly on the shared border between two adjacent zones to span both automatically.
- **Mid-Drag Layout Cycling & Right-Click Toggle:** Scroll the mouse wheel while holding `⇧` mid-drag to cycle active layouts live on the hovered display, or right-click mid-drag to toggle zone snapping on/off.
- **Interactive Grid & Canvas Layout Editor (`⌃⌥\``):** Includes **11 built-in templates** (`Priority Grid`, `Columns (2 / 3 / 4)`, `32:9 Cockpit`, `Ultrawide Studio`, `Focus + Stack`, `Grid (2×2 / 3×2)`, `Rows (2)`, and `Canvas Focus`) plus custom **Grid** (click-to-split, shared-divider seam dragging, multi-zone merge) and **Canvas** (freeform overlapping move/resize) editors with per-layout **Outer Margin** and **Zone Gap** (`0–32 pt`) controls.
- **Port-Independent Per-Monitor Profile Memory:** Saves distinct layouts per physical monitor using both CoreGraphics Display UUIDs and EDID hardware fingerprints (`Vendor + Model + Serial + DisplayName`), automatically restoring each monitor's layout across dock/undock transitions—even when plugged into a different USB-C / Thunderbolt port—with a dedicated **Settings → Displays** tab for connected and offline remembered displays.
- **Global Carbon Keyboard Shortcuts:** Zero-Input-Monitoring-prompt global hotkeys (`⌃⌥1–9` direct zone jump, `⌃⌥←/→` cycle zones, `⌃⌥↑` maximize, `⌃⌥↓` restore pre-snap frame, `⌃⌥Tab` move to next display, `⌃⌥\`` Layout Editor, `⌃⌥\` cycle layout).
- **Workspace Scenes & CLI Automation:** Snapshot and restore multi-window workspace arrangements from the menu bar or via CLI (`--status`, `--list-layouts`, `--set-layout`, `--snap-zone`, `--maximize`, `--restore`, `--capture-scene`, `--restore-scene`, `--check-updates`).
- **Hybrid 1-Click In-App Updater & Bundled Changelog:** Checks GitHub Releases automatically, presents release notes and post-update **What's New** summaries, and installs prebuilt `.app.zip` updates (with local `Apple Development` certificate re-signing to preserve macOS Accessibility permissions) or source tarballs in place.

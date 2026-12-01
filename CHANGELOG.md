# Changelog

All notable changes to ZoneLatch are documented in this file.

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

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="ZoneLatch"
BUNDLE_ID="com.zonelatch.app"
INSTALL_DIR="$HOME/Applications"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"
LOGS_DIR="$HOME/Library/Logs"

echo "==> Building $APP_NAME (release)..."
cd "$PROJECT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
if [[ ! -x "$BIN_PATH" ]]; then
    echo "Error: release binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Stopping any running $APP_NAME instance..."
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 0.4

CONFIG_SUPPORT_DIR="$HOME/Library/Application Support/$APP_NAME"
if [[ -f "$CONFIG_SUPPORT_DIR/config.json" ]]; then
    cp "$CONFIG_SUPPORT_DIR/config.json" "$CONFIG_SUPPORT_DIR/config.pre-update.backup.json"
    echo "==> Backed up user config to $CONFIG_SUPPORT_DIR/config.pre-update.backup.json"
fi

echo "==> Creating app bundle at $APP_BUNDLE..."
mkdir -p "$INSTALL_DIR" "$LOGS_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$PROJECT_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
if [[ -f "$PROJECT_DIR/CHANGELOG.md" ]]; then
    cp "$PROJECT_DIR/CHANGELOG.md" "$APP_BUNDLE/Contents/Resources/CHANGELOG.md"
fi

echo "==> Generating AppIcon.icns..."
ICON_TMP="$(mktemp -d)"
trap 'rm -rf "$ICON_TMP"' EXIT
ICONSET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET"

swift - "$ICONSET" <<'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let sizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(pixelSize: CGFloat) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(pixelSize),
        pixelsHigh: Int(pixelSize),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
    let inset = pixelSize * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cornerRadius, yRadius: cornerRadius)

    let bgGradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.09, green: 0.16, blue: 0.32, alpha: 1.0),
        NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.18, alpha: 1.0)
    ])
    bgGradient?.draw(in: cardPath, angle: -90)

    NSColor.white.withAlphaComponent(0.16).setStroke()
    cardPath.lineWidth = max(1, pixelSize * 0.012)
    cardPath.stroke()

    // Draw FancyZones-style 3-zone Focus + Stack layout inside the icon
    let pad = cardRect.width * 0.14
    let inner = cardRect.insetBy(dx: pad, dy: pad * 1.08)
    let gap = max(1.5, pixelSize * 0.026)
    let zoneRadius = max(2, pixelSize * 0.045)

    let leftW = (inner.width - gap) * 0.56
    let rightW = inner.width - gap - leftW
    let halfH = (inner.height - gap) * 0.5

    let heroZone = NSRect(x: inner.minX, y: inner.minY, width: leftW, height: inner.height)
    let topRightZone = NSRect(x: inner.minX + leftW + gap, y: inner.minY + halfH + gap, width: rightW, height: halfH)
    let botRightZone = NSRect(x: inner.minX + leftW + gap, y: inner.minY, width: rightW, height: halfH)

    // Highlighted Hero Zone (Electric Cyan-Blue)
    let heroPath = NSBezierPath(roundedRect: heroZone, xRadius: zoneRadius, yRadius: zoneRadius)
    let heroGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.18, green: 0.67, blue: 1.0, alpha: 0.95),
        NSColor(calibratedRed: 0.10, green: 0.44, blue: 0.92, alpha: 0.95)
    ])
    heroGrad?.draw(in: heroPath, angle: -90)
    NSColor.white.withAlphaComponent(0.55).setStroke()
    heroPath.lineWidth = max(1, pixelSize * 0.014)
    heroPath.stroke()

    // Secondary Stacked Zones
    for zRect in [topRightZone, botRightZone] {
        let zPath = NSBezierPath(roundedRect: zRect, xRadius: zoneRadius, yRadius: zoneRadius)
        NSColor(calibratedRed: 0.22, green: 0.56, blue: 0.96, alpha: 0.28).setFill()
        zPath.fill()
        NSColor(calibratedRed: 0.40, green: 0.75, blue: 1.0, alpha: 0.80).setStroke()
        zPath.lineWidth = max(1, pixelSize * 0.014)
        zPath.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (name, size) in sizes {
    if let data = renderIcon(pixelSize: size) {
        try? data.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
    }
}
SWIFT

if iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns" 2>/dev/null; then
    echo "    AppIcon.icns created."
else
    echo "    Warning: iconutil failed, continuing without custom icon."
fi

DEV_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ {print $2; exit}')"
if [[ -n "$DEV_IDENTITY" ]] && codesign --force --deep --sign "$DEV_IDENTITY" "$APP_BUNDLE" 2>/dev/null; then
    echo "==> Code signed $APP_BUNDLE with '$DEV_IDENTITY'."
else
    echo "==> Ad-hoc code signing $APP_BUNDLE..."
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "==> Registering app bundle with LaunchServices and starting $APP_NAME..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" 2>/dev/null || true
open -n "$APP_BUNDLE"

sleep 1.2
if pgrep -x "$APP_NAME" >/dev/null; then
    echo "==> $APP_NAME is installed and running (PID $(pgrep -x "$APP_NAME" | tr '\n' ' '))."
else
    echo "Warning: $APP_NAME did not appear running yet; check $LOGS_DIR/ZoneLatch.log" >&2
    exit 1
fi

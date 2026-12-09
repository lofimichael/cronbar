// Generates Resources/CronBar.icns: indigo→teal gradient tile + white clock badge.
// Usage: swift scripts/make-icon.swift
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

// Gradient tile (squircle-ish rounded rect).
let rect = NSRect(x: 0, y: 0, width: size, height: size)
let path = NSBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), xRadius: 200, yRadius: 200)
let gradient = NSGradient(colors: [
    NSColor(red: 0.32, green: 0.30, blue: 0.95, alpha: 1),
    NSColor(red: 0.10, green: 0.72, blue: 0.75, alpha: 1),
])!
gradient.draw(in: path, angle: 225)

// White clock badge symbol, centered.
let cfg = NSImage.SymbolConfiguration(pointSize: 540, weight: .semibold)
    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
if let sym = NSImage(systemSymbolName: "clock.badge.checkmark", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
    let s = sym.size
    sym.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height))
}
image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fputs("error: could not render PNG\n", stderr); exit(1)
}
let tmp = NSTemporaryDirectory() + "cronbar-icon.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: tmp)
try fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)
try png.write(to: URL(fileURLWithPath: tmp + "/icon_512x512@2x.png"))
// Downscaled set via sips happens in the shell wrapper below (see scripts/make-icon.sh).
print(tmp)

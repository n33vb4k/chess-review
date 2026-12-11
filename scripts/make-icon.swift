// Renders the app icon (1024×1024): a white knight on a green board-coloured tile.
// Usage: swift scripts/make-icon.swift
import AppKit

let size = 1024.0
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let knight = NSImage(contentsOf: root.appendingPathComponent("App/Resources/Assets.xcassets/wN.imageset/wN.svg"))!
// Draw into an explicit 1024px bitmap (lockFocus on NSImage would render at 2x on Retina).
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let squares = [NSColor(red: 0.45, green: 0.58, blue: 0.32, alpha: 1), NSColor(red: 0.40, green: 0.53, blue: 0.28, alpha: 1)]
for r in 0..<4 { for c in 0..<4 {
  squares[(r + c) % 2].setFill()
  NSRect(x: Double(c) * size / 4, y: Double(r) * size / 4, width: size / 4, height: size / 4).fill()
}}
knight.draw(in: NSRect(x: size * 0.14, y: size * 0.12, width: size * 0.72, height: size * 0.72))
NSGraphicsContext.current = nil
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: root.appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"))

// Draws the app icon: the menu bar pill fading to an outline, with the orange dot left inside it.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let context = NSGraphicsContext.current!.cgContext

let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
context.addPath(platePath)
context.clip()
let colors = [CGColor(gray: 0.20, alpha: 1), CGColor(gray: 0.07, alpha: 1)] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])

let pill = CGRect(x: 232, y: 392, width: 560, height: 240)
context.addPath(CGPath(roundedRect: pill, cornerWidth: 120, cornerHeight: 120, transform: nil))
context.setStrokeColor(CGColor(gray: 1, alpha: 0.34))
context.setLineWidth(16)
context.setLineCap(.round)
context.setLineDash(phase: 0, lengths: [34, 40])
context.strokePath()

context.setFillColor(CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1))
context.fillEllipse(in: CGRect(x: 512 - 62, y: 512 - 62, width: 124, height: 124))
image.unlockFocus()

let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let rect = NSRect(x: 0, y: 0, width: size, height: size)
NSColor.clear.setFill()
rect.fill()

let inset = rect.insetBy(dx: 80, dy: 80)
let background = NSBezierPath(roundedRect: inset, xRadius: 210, yRadius: 210)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.055, green: 0.647, blue: 0.914, alpha: 1),
    NSColor(calibratedRed: 0.114, green: 0.306, blue: 0.847, alpha: 1),
])!
gradient.draw(in: background, angle: -45)

let screen = NSBezierPath(roundedRect: NSRect(x: 250, y: 330, width: 524, height: 360), xRadius: 48, yRadius: 48)
NSColor(calibratedRed: 0.012, green: 0.106, blue: 0.235, alpha: 0.9).setFill()
screen.fill()

let play = NSBezierPath()
play.move(to: NSPoint(x: 455, y: 430))
play.line(to: NSPoint(x: 640, y: 510))
play.line(to: NSPoint(x: 455, y: 590))
play.close()
NSColor(calibratedRed: 0.490, green: 0.827, blue: 0.988, alpha: 1).setFill()
play.fill()

NSColor(calibratedRed: 0.729, green: 0.902, blue: 0.992, alpha: 0.9).setFill()
NSBezierPath(ovalIn: NSRect(x: 292, y: 250, width: 56, height: 56)).fill()
NSBezierPath(ovalIn: NSRect(x: 676, y: 250, width: 56, height: 56)).fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Failed to render app icon\n", stderr)
    exit(1)
}

try png.write(to: URL(fileURLWithPath: output))

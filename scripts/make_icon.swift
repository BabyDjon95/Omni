import AppKit

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
NSGraphicsContext.current?.imageInterpolation = .high

let full = NSRect(x: 0, y: 0, width: size, height: size)
let inset: CGFloat = 90
let rect = full.insetBy(dx: inset, dy: inset)
let radius: CGFloat = 210
let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

// Ice dark gradient background, no extra details.
let top = NSColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 1)
let bottom = NSColor(srgbRed: 0.07, green: 0.07, blue: 0.07, alpha: 1)
path.addClip()
NSGradient(starting: top, ending: bottom)?.draw(in: full, angle: -90)

// Omni Pill ring in ice white.
let pillW: CGFloat = 360
let pillH: CGFloat = 620
let pillRect = NSRect(x: (CGFloat(size) - pillW) / 2,
                      y: (CGFloat(size) - pillH) / 2,
                      width: pillW, height: pillH)
let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillW / 2, yRadius: pillW / 2)
pill.lineWidth = 76
NSColor(srgbRed: 0.90, green: 0.90, blue: 0.90, alpha: 1).setStroke()
pill.stroke()

image.unlockFocus()
guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("icon render failed")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

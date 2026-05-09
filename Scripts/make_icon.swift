import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources", isDirectory: true)
let iconset = resources.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let size = CGSize(width: 1024, height: 1024)
let image = NSImage(size: size)
let bounds = CGRect(origin: .zero, size: size)

image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else {
    fatalError("Could not create drawing context")
}

context.setShouldAntialias(true)
context.setAllowsAntialiasing(true)

let rounded = CGPath(
    roundedRect: bounds.insetBy(dx: 64, dy: 64),
    cornerWidth: 220,
    cornerHeight: 220,
    transform: nil
)

context.saveGState()
context.addPath(rounded)
context.clip()

let background = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
        NSColor(calibratedRed: 0.04, green: 0.09, blue: 0.12, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.02, green: 0.37, blue: 0.43, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.20, alpha: 1).cgColor
    ] as CFArray,
    locations: [0.0, 0.58, 1.0]
)!
context.drawLinearGradient(
    background,
    start: CGPoint(x: 120, y: 980),
    end: CGPoint(x: 940, y: 120),
    options: []
)

context.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
context.setLineWidth(4)
for offset in stride(from: -640.0, through: 1500.0, by: 160.0) {
    context.move(to: CGPoint(x: offset, y: 0))
    context.addLine(to: CGPoint(x: offset + 720, y: 1024))
    context.strokePath()
}
context.restoreGState()

let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
shadow.shadowBlurRadius = 32
shadow.shadowOffset = CGSize(width: 0, height: -14)
shadow.set()

let portalRect = CGRect(x: 230, y: 224, width: 564, height: 564)
context.addEllipse(in: portalRect)
context.setFillColor(NSColor.white.withAlphaComponent(0.92).cgColor)
context.fillPath()

NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0)

let innerRect = portalRect.insetBy(dx: 74, dy: 74)
context.addEllipse(in: innerRect)
context.setFillColor(NSColor(calibratedRed: 0.03, green: 0.14, blue: 0.17, alpha: 1).cgColor)
context.fillPath()

let swirlGradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [
        NSColor(calibratedRed: 0.19, green: 0.94, blue: 0.82, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.98, green: 0.74, blue: 0.28, alpha: 1).cgColor
    ] as CFArray,
    locations: [0.0, 1.0]
)!

context.saveGState()
context.addEllipse(in: innerRect.insetBy(dx: 22, dy: 22))
context.clip()
context.drawRadialGradient(
    swirlGradient,
    startCenter: CGPoint(x: 388, y: 622),
    startRadius: 30,
    endCenter: CGPoint(x: 554, y: 456),
    endRadius: 250,
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
)

context.setBlendMode(.screen)
context.setStrokeColor(NSColor.white.withAlphaComponent(0.48).cgColor)
context.setLineWidth(30)
context.setLineCap(.round)
for i in 0..<3 {
    let inset = CGFloat(i) * 70
    context.addArc(
        center: CGPoint(x: 512, y: 512),
        radius: 198 - inset,
        startAngle: CGFloat(0.25 + Double(i) * 0.45),
        endAngle: CGFloat(4.85 + Double(i) * 0.38),
        clockwise: false
    )
    context.strokePath()
}
context.restoreGState()
context.setBlendMode(.normal)

let pinPath = NSBezierPath()
pinPath.move(to: CGPoint(x: 512, y: 744))
pinPath.curve(to: CGPoint(x: 650, y: 600), controlPoint1: CGPoint(x: 594, y: 744), controlPoint2: CGPoint(x: 650, y: 686))
pinPath.curve(to: CGPoint(x: 512, y: 308), controlPoint1: CGPoint(x: 650, y: 498), controlPoint2: CGPoint(x: 560, y: 388))
pinPath.curve(to: CGPoint(x: 374, y: 600), controlPoint1: CGPoint(x: 464, y: 388), controlPoint2: CGPoint(x: 374, y: 498))
pinPath.curve(to: CGPoint(x: 512, y: 744), controlPoint1: CGPoint(x: 374, y: 686), controlPoint2: CGPoint(x: 430, y: 744))
pinPath.close()

NSColor.white.setFill()
pinPath.fill()

context.addEllipse(in: CGRect(x: 458, y: 584, width: 108, height: 108))
context.setFillColor(NSColor(calibratedRed: 0.03, green: 0.20, blue: 0.23, alpha: 1).cgColor)
context.fillPath()

context.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
context.setLineWidth(12)
context.addPath(rounded)
context.strokePath()

image.unlockFocus()

func writePNG(_ image: NSImage, to url: URL, side: CGFloat) throws {
    let output = NSImage(size: CGSize(width: side, height: side))
    output.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(
        in: CGRect(x: 0, y: 0, width: side, height: side),
        from: bounds,
        operation: .copy,
        fraction: 1
    )
    output.unlockFocus()

    guard
        let tiff = output.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let png = bitmap.representation(using: .png, properties: [:])
    else {
        fatalError("Could not encode \(url.lastPathComponent)")
    }
    try png.write(to: url)
}

// NSImage lockFocus renders at the current backing scale. On Retina Macs this
// uses 2 physical pixels per point, so draw at half the desired pixel side.
try writePNG(image, to: resources.appendingPathComponent("TeleportIcon-1024.png"), side: 512)

let iconSpecs: [(String, CGFloat)] = [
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

for (name, side) in iconSpecs {
    try writePNG(image, to: iconset.appendingPathComponent(name), side: side / 2)
}

print(resources.appendingPathComponent("TeleportIcon-1024.png").path)
print(iconset.path)

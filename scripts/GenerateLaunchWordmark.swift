import AppKit
import CoreText

let root = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : URL(fileURLWithPath: FileManager.default.currentDirectoryPath).path
let fontURL = URL(fileURLWithPath: "\(root)/Eureka/Fonts/BreeSerif-Regular.ttf") as CFURL
guard let descs = CTFontManagerCreateFontDescriptorsFromURL(fontURL) as? [CTFontDescriptor],
      let desc = descs.first else {
    fputs("font load failed\n", stderr)
    exit(1)
}
let ct = CTFontCreateWithFontDescriptor(desc, 48, nil)
let text = "Eureka" as CFString
let color = CGColor(red: 45 / 255, green: 45 / 255, blue: 45 / 255, alpha: 1)
let attrs: [NSAttributedString.Key: Any] = [
    .font: ct as NSFont,
    .foregroundColor: NSColor(cgColor: color)!,
    .kern: -2.4
]
let astr = NSAttributedString(string: text as String, attributes: attrs)
let line = CTLineCreateWithAttributedString(astr)
var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
let width = CGFloat(ceil(CTLineGetTypographicBounds(line, &ascent, &descent, &leading)))
let height = CGFloat(ceil(ascent + descent))
let pad: CGFloat = 4
let imgSize = NSSize(width: width + pad * 2, height: height + pad * 2)
let img = NSImage(size: imgSize)
img.lockFocus()
NSColor.clear.setFill()
NSRect(origin: .zero, size: imgSize).fill()
let ctx = NSGraphicsContext.current!.cgContext
ctx.textPosition = CGPoint(x: pad, y: pad + descent)
CTLineDraw(line, ctx)
img.unlockFocus()
guard let tiff = img.tiffRepresentation, NSBitmapImageRep(data: tiff) != nil else {
    fputs("bitmap failed\n", stderr)
    exit(1)
}
func writePNG(scale: CGFloat, suffix: String) {
    let w = Int(imgSize.width * scale)
    let h = Int(imgSize.height * scale)
    let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
    img.draw(
        in: NSRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)),
        from: .zero,
        operation: .copy,
        fraction: 1,
        respectFlipped: false,
        hints: [.interpolation: NSImageInterpolation.high.rawValue]
    )
    NSGraphicsContext.restoreGraphicsState()
    guard let data = out.representation(using: .png, properties: [:]) else {
        fputs("png failed\n", stderr)
        exit(1)
    }
    let path = "\(root)/Eureka/Assets.xcassets/LaunchWordmark.imageset/LaunchWordmark\(suffix).png"
    try! data.write(to: URL(fileURLWithPath: path))
    print(path)
}
try FileManager.default.createDirectory(
    atPath: "\(root)/Eureka/Assets.xcassets/LaunchWordmark.imageset",
    withIntermediateDirectories: true
)
writePNG(scale: 2, suffix: "@2x")
writePNG(scale: 3, suffix: "@3x")

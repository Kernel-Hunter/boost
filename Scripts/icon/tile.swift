// Puts a square render on the macOS icon shape, or cuts the menu bar mark out
// of a shape render. Usage: tile icon <render.png> <out.png> <light|dark>
//                           tile mark|cutout <render.png> <out.png> [size]
import AppKit
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 4, let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, nil),
      let render = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("tile icon|mark <in> <out> [light|dark]") }
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func canvas(_ size: Int) -> CGContext {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    return context
}
func save(_ image: CGImage) {
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, image, nil)
    guard CGImageDestinationFinalize(out) else { fatalError("could not write \(args[3])") }
}

/// The part of a picture that is not empty, in the middle of a square.
func trimmed(_ image: CGImage, to size: Int) -> CGImage {
    let side = image.width, full = canvas(side)
    full.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    let bytes = full.data!.bindMemory(to: UInt8.self, capacity: full.bytesPerRow * side)
    var box = (left: side, right: 0, top: side, bottom: 0)
    for y in 0..<side { for x in 0..<side where bytes[y * full.bytesPerRow + x * 4 + 3] > 20 {
        box = (min(box.left, x), max(box.right, x), min(box.top, y), max(box.bottom, y))
    } }
    let cut = full.makeImage()!.cropping(to: CGRect(x: box.left, y: box.top, width: box.right - box.left + 1, height: box.bottom - box.top + 1))!
    let context = canvas(size), scale = CGFloat(size) / CGFloat(max(cut.width, cut.height))
    let fitted = CGSize(width: CGFloat(cut.width) * scale, height: CGFloat(cut.height) * scale)
    context.draw(cut, in: CGRect(x: (CGFloat(size) - fitted.width) / 2, y: (CGFloat(size) - fitted.height) / 2, width: fitted.width, height: fitted.height))
    return context.makeImage()!
}

if args[1] == "cutout" {
    save(trimmed(render, to: args.count > 4 ? Int(args[4])! : 256))
} else if args[1] == "mark" {
    // Brightness becomes opacity.
    let side = render.width
    let grey = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                         bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    grey.draw(render, in: CGRect(x: 0, y: 0, width: side, height: side))
    let light = grey.data!.bindMemory(to: UInt8.self, capacity: side * side)
    var pixels = [UInt8](repeating: 0, count: side * side * 4)
    for i in 0..<side * side { pixels[i * 4 + 3] = UInt8(min(255, Int(light[i]) * 255 / 236)) }
    let shape = pixels.withUnsafeMutableBytes { bytes in
        CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    }
    save(trimmed(shape, to: 108))
} else {
    let context = canvas(1024), dark = args.last == "dark"
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.30))
    context.addPath(shape); context.setFillColor(CGColor(gray: dark ? 0.1 : 0.9, alpha: 1)); context.fillPath()
    context.restoreGState()
    context.saveGState()
    context.addPath(shape); context.clip()
    context.draw(render, in: tile)
    // A thin lit edge, brighter at the top, as if the tile had thickness.
    context.addPath(shape); context.setLineWidth(5); context.replacePathWithStrokedPath(); context.clip()
    let edge = [CGColor(gray: 1, alpha: dark ? 0.30 : 0.95), CGColor(gray: dark ? 1 : 0, alpha: 0.06)] as CFArray
    context.drawLinearGradient(CGGradient(colorsSpace: space, colors: edge, locations: [0, 1])!,
                               start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    context.restoreGState()
    save(context.makeImage()!)
}

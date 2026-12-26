import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum IconError: Error { case missingDirectory, imageCreationFailed, writeFailed(URL) }

func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255,
            alpha: alpha)
}

func drawIcon(pixels: Int) throws -> CGImage {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw IconError.imageCreationFailed
    }
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    func rounded(_ rect: CGRect, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    func gradient(_ shape: CGPath, colors: [CGColor], from start: CGPoint, to end: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) else { return }
        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    let tile = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 184)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -11), blur: 28, color: color(0x002e41, alpha: 0.33))
    context.setFillColor(color(0x07536a))
    context.addPath(tile)
    context.fillPath()
    context.restoreGState()
    gradient(tile, colors: [color(0x06475f), color(0x118f8f), color(0x55e3ce)],
             from: CGPoint(x: 198, y: 150), to: CGPoint(x: 832, y: 893))

    context.saveGState()
    context.addPath(tile)
    context.clip()
    context.setLineCap(.round)
    for (offset, opacity) in [(CGFloat(0), CGFloat(0.42)), (62, 0.23), (124, 0.12)] {
        context.beginPath()
        context.move(to: CGPoint(x: 218, y: 400 - offset))
        context.addQuadCurve(to: CGPoint(x: 510, y: 426 - offset), control: CGPoint(x: 360, y: 512 - offset))
        context.addQuadCurve(to: CGPoint(x: 806, y: 450 - offset), control: CGPoint(x: 664, y: 338 - offset))
        context.setStrokeColor(color(0xb6fff0, alpha: opacity))
        context.setLineWidth(24)
        context.strokePath()
    }
    context.restoreGState()

    let wheel = rounded(CGRect(x: 394, y: 288, width: 236, height: 438), radius: 118)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 25, color: color(0x053e51, alpha: 0.45))
    context.setFillColor(color(0xbdfff2))
    context.addPath(wheel)
    context.fillPath()
    context.restoreGState()
    gradient(wheel, colors: [color(0x90ecd9), color(0xf1fff9)],
             from: CGPoint(x: 420, y: 288), to: CGPoint(x: 586, y: 726))

    let groove = rounded(CGRect(x: 472, y: 375, width: 80, height: 264), radius: 40)
    gradient(groove, colors: [color(0x0b5868), color(0x189c97)],
             from: CGPoint(x: 472, y: 375), to: CGPoint(x: 552, y: 639))
    context.setFillColor(color(0xe6fff5))
    for y: CGFloat in [451, 499, 547] {
        context.addPath(rounded(CGRect(x: 489, y: y, width: 46, height: 16), radius: 8))
        context.fillPath()
    }

    guard let image = context.makeImage() else { throw IconError.imageCreationFailed }
    return image
}

guard CommandLine.arguments.count == 2 else { throw IconError.missingDirectory }
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let file = directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        let image = try drawIcon(pixels: size * scale)
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw IconError.writeFailed(file)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw IconError.writeFailed(file) }
    }
}

import Foundation
import CoreGraphics
import ImageIO

func pixels(_ file: URL, _ size: Int) throws -> Data {
    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          image.width == size, image.height == size,
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 4 * size, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let buffer = context.data else { throw CocoaError(.fileReadCorruptFile) }
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return Data(bytes: buffer, count: 4 * size * size)
}

// Asset compilation can change PNG encoding. Compare the rendered pixels.
let app = URL(fileURLWithPath: CommandLine.arguments[1])
let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("FoiliOS/FoilIOSApp/Assets.xcassets/AppIcon.appiconset")
do {
    for (packed, source, side) in [
        ("AppIcon60x60@2x.png", "Icon-60@2x.png", 120),
        ("AppIcon76x76@2x~ipad.png", "Icon-76@2x.png", 152)
    ] {
        let expected = try pixels(catalog.appendingPathComponent(source), side)
        guard try pixels(app.appendingPathComponent(packed), side) == expected else {
            print("FAIL packaged icon differs from Foil catalog: \(packed)")
            exit(1)
        }
    }
    print("PASS packaged iPhone and iPad icons match the Foil catalog")
} catch {
    print("FAIL could not decode app icons")
    exit(1)
}

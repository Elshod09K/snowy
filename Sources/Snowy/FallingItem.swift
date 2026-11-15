import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

/// A picture that falls from the sky in place of snowflakes. Only a small local copy is kept,
/// so the choice survives a relaunch without holding on to the original file.
enum FallingItem {
    static let importTypes: [UTType] = [.png, .jpeg, .heic, .tiff, .webP, .gif]
    private static let edge = 128
    private static let maximumFileBytes = 64 * 1024 * 1024

    static var storedURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Snowy", isDirectory: true)
            .appendingPathComponent("falling-item.png")
    }

    /// Decodes at most a small thumbnail, whatever the size of the chosen file.
    static func thumbnail(at url: URL) -> CGImage? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0,
              size <= maximumFileBytes,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: edge
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func save(_ image: CGImage) -> Bool {
        guard let url = storedURL else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
        } catch { return false }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString,
                                                                1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }

    static func removeStored() {
        if let url = storedURL { try? FileManager.default.removeItem(at: url) }
    }

    /// A square, premultiplied, mipmapped texture with the picture fitted and centred inside it.
    static func texture(from image: CGImage, device: MTLDevice, queue: MTLCommandQueue) -> MTLTexture? {
        guard image.width > 0, image.height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8,
                                      bytesPerRow: edge * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let scale = CGFloat(edge) / CGFloat(max(image.width, image.height))
        let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (CGFloat(edge) - width) / 2, y: (CGFloat(edge) - height) / 2,
                                       width: width, height: height))
        guard let data = context.data else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: edge,
                                                                  height: edge, mipmapped: true)
        descriptor.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, edge, edge), mipmapLevel: 0, withBytes: data,
                        bytesPerRow: edge * 4)
        if let command = queue.makeCommandBuffer(), let blit = command.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            command.commit()
        }
        return texture
    }
}

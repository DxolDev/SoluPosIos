import Foundation
import CoreGraphics
import ImageIO

/// Decodifica la foto del producto ya reducida, sin guardar el original.
enum ProductImage {
    /// Lado mayor en píxeles: unos 180 pt de alto a 3x, con margen para fotos anchas.
    static let maxPixelSize = 720

    /// nil si los bytes no son una imagen.
    static func decode(_ data: Data) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}

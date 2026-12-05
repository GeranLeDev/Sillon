import CoreImage
import SwiftUI
import UIKit

/// Memory cache for cover images and their average colour.
final class ArtworkStore: @unchecked Sendable {
    static let shared = ArtworkStore()
    private let images = NSCache<NSString, UIImage>()
    private let colors = NSCache<NSString, UIColor>()
    private let ci = CIContext(options: [.workingColorSpace: NSNull()])

    func cached(_ key: String) -> UIImage? { images.object(forKey: key as NSString) }

    func image(for key: String) -> UIImage? {
        if let i = images.object(forKey: key as NSString) { return i }
        guard let i = UIImage(contentsOfFile: LibraryPaths.artwork.appendingPathComponent(key).path) else { return nil }
        let decoded = i.preparingForDisplay() ?? i
        images.setObject(decoded, forKey: key as NSString)
        return decoded
    }

    func load(_ key: String) async -> UIImage? {
        if let i = cached(key) { return i }
        return await Task.detached(priority: .userInitiated) { self.image(for: key) }.value
    }

    /// Average colour of the cover, pulled toward a darker, richer tone for backgrounds.
    func color(for key: String?) async -> Color? {
        guard let key else { return nil }
        if let c = colors.object(forKey: key as NSString) { return Color(c) }
        return await Task.detached(priority: .utility) { () -> Color? in
            guard let img = self.image(for: key), let cg = img.cgImage else { return nil }
            let input = CIImage(cgImage: cg)
            guard let f = CIFilter(name: "CIAreaAverage",
                                   parameters: [kCIInputImageKey: input, kCIInputExtentKey: CIVector(cgRect: input.extent)]),
                  let out = f.outputImage else { return nil }
            var px = [UInt8](repeating: 0, count: 4)
            self.ci.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: nil)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
                .getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let ui = UIColor(hue: h, saturation: min(1, s * 1.25 + 0.08), brightness: min(max(b, 0.32), 0.62), alpha: 1)
            self.colors.setObject(ui, forKey: key as NSString)
            return Color(ui)
        }.value
    }
}

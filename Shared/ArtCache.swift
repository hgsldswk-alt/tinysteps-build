import SwiftUI
import UIKit

enum ArtCache {
    private static let prepared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        #if WIDGET_EXTENSION
        cache.totalCostLimit = 5 * 1024 * 1024
        #else
        cache.totalCostLimit = 48 * 1024 * 1024
        #endif
        return cache
    }()

    private static func key(_ name: String) -> String {
        #if WIDGET_EXTENSION
        return "Small" + name
        #else
        return name
        #endif
    }

    static func preload() async {
        await Task.detached(priority: .userInitiated) { prepareForExport() }.value
    }

    static func prepareForExport() {
        #if WIDGET_EXTENSION
        let small = true
        #else
        let small = false
        #endif
        for name in ArtManifest.names where name.hasPrefix("Small") == small {
            let id = name as NSString
            guard prepared.object(forKey: id) == nil else { continue }
            autoreleasepool {
                guard let source = UIImage(named: name, in: .main, compatibleWith: nil) else { return }
                var image = source.preparingForDisplay() ?? source
                if name.hasSuffix("KnockFabric"), let cg = image.cgImage {
                    let scale = CGFloat(cg.height) / (small ? 34 : 58)
                    image = UIImage(cgImage: cg, scale: scale, orientation: image.imageOrientation)
                } else if name == "PaperWeave", let cg = image.cgImage {
                    image = UIImage(cgImage: cg, scale: 3, orientation: image.imageOrientation)
                }
                let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
                prepared.setObject(image, forKey: id, cost: cost)
            }
        }
    }

    static func image(_ name: String) -> Image {
        let id = key(name)
        if let bitmap = prepared.object(forKey: id as NSString) { return Image(uiImage: bitmap) }
        return Image(decorative: id, bundle: .main)
    }
}

struct ArtImage: View {
    private let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        ArtCache.image(name).renderingMode(.original).resizable().scaledToFit()
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct ArtFill: View {
    private let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        GeometryReader { proxy in
            ArtCache.image(name).renderingMode(.original).resizable().scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

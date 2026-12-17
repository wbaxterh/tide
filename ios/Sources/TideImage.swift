import SwiftUI
import ImageIO

private final class NoImageRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private enum Pictures {
    static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config, delegate: NoImageRedirect(), delegateQueue: nil)
    }()

    static func load(_ src: String) async throws -> UIImage? {
        if let hit = cache.object(forKey: src as NSString) { return hit }
        var data = Data()
        if src.wholeMatch(of: try Regex("asset:[A-Za-z0-9_-]+\\.(png|jpg|jpeg)")) != nil {
            guard let file = Bundle.main.url(forResource: String(src.dropFirst(6)),
                                             withExtension: nil, subdirectory: "images") else { return nil }
            data = try Data(contentsOf: file)
        } else {
            guard let url = URL(string: src), url.host != nil,
                  url.scheme == "https" || (url.scheme == "http" && url.host == "127.0.0.1") else { return nil }
            let (bytes, response) = try await session.bytes(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                bytes.task.cancel()
                return nil
            }
            for try await byte in bytes {
                if data.count == 1_048_576 { bytes.task.cancel(); return nil }
                data.append(byte)
            }
        }
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int,
              (1...4096).contains(w), (1...4096).contains(h), w * h <= 4_194_304,
              let raster = CGImageSourceCreateImageAtIndex(source, 0,
                  [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: raster)
        cache.setObject(image, forKey: src as NSString, cost: raster.bytesPerRow * h)
        return image
    }
}

struct TideImage: View {
    let node: TideNode
    @State private var picture: UIImage?
    @State private var failed = false

    var body: some View {
        let src = node.text("url")
        let status = node.text(failed ? "fallback" : "placeholder")
        Color.clear.frame(maxWidth: .infinity).frame(height: CGFloat(node.number("height")))
            .overlay {
                if let picture {
                    let image = Image(uiImage: picture).resizable()
                    switch node.text("fit") {
                    case "contain": image.scaledToFit()
                    case "fill": image
                    default: image.scaledToFill()
                    }
                } else { Text(status) }
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(Text(node.text("label")))
            .accessibilityValue(Text(picture == nil ? status : ""))
            .task(id: src) {
                let result = try? await Pictures.load(src)
                guard !Task.isCancelled else { return }
                picture = result
                failed = result == nil
            }
    }
}

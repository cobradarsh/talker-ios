import Foundation
import Photos
import UIKit
import Vision

/// Screenshots of her profile or the chat: found in Photos, made small enough to send, or read on the phone.
enum Shots {
    /// A JPEG no larger than `maxSide` on its long edge. An iPhone screenshot is a 16-bit Display P3 PNG of several
    /// megabytes; this is a few hundred kilobytes and still easy to read.
    static func jpeg(_ image: UIImage, maxSide: CGFloat = 2000, quality: CGFloat = 0.72) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let k = min(1, maxSide / max(pixels.width, pixels.height))
        let target = CGSize(width: floor(pixels.width * k), height: floor(pixels.height * k))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let small = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return small.jpegData(compressionQuality: quality)
    }

    static func jpeg(data: Data) -> Data? { UIImage(data: data).flatMap { jpeg($0) } }

    static func allowed() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited { return true }
        guard status == .notDetermined else { return false }
        let asked = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return asked == .authorized || asked == .limited
    }

    /// Photos access was refused (or is not allowed on this phone): "Last screenshot" cannot work until it is given.
    static var refused: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .denied || status == .restricted
    }

    /// The newest screenshots taken within the last `minutes`, oldest first. Older ones are left alone: an old
    /// screenshot is probably of something else.
    static func recent(_ count: Int = 3, minutes: Double = 15) async -> [Data] {
        guard await allowed() else { return [] }
        let options = PHFetchOptions()
        let since = Date().addingTimeInterval(-minutes * 60) as NSDate
        options.predicate = NSPredicate(format: "creationDate > %@", since)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        let screen = await MainActor.run { UIScreen.main.nativeBounds.size }
        let sw = Int(min(screen.width, screen.height)), sh = Int(max(screen.width, screen.height))
        var picked: [PHAsset] = []
        assets.enumerateObjects { asset, _, stop in
            // Tagged as a screenshot, or exactly the size of this screen (some tools save untagged ones).
            let screenSized = min(asset.pixelWidth, asset.pixelHeight) == sw && max(asset.pixelWidth, asset.pixelHeight) == sh
            if asset.mediaSubtypes.contains(.photoScreenshot) || screenSized { picked.append(asset) }
            if picked.count >= count { stop.pointee = true }
        }
        var out: [Data] = []
        for asset in picked {
            if let d = await data(of: asset) { out.append(d) }
        }
        return out.reversed()
    }

    private static func data(of asset: PHAsset) async -> Data? {
        await withCheckedContinuation { (cont: CheckedContinuation<Data?, Never>) in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.version = .current
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                cont.resume(returning: data.flatMap { jpeg(data: $0) })
            }
        }
    }

    /// The text in a screenshot, read on this iPhone (used when there is no Claude key).
    static func text(in jpeg: Data) async -> String {
        guard let cg = UIImage(data: jpeg)?.cgImage else { return "" }
        return await withCheckedContinuation { (cont: CheckedContinuation<String, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                cont.resume(returning: lines.joined(separator: "\n"))
            }
        }
    }
}

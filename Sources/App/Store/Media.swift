import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Фото дневника: уменьшенные копии в папке приложения.
enum Media {
    private static let cache = NSCache<NSString, UIImage>()
    static var dir: URL {
        let d = URL.applicationSupportDirectory.appending(path: "Media")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Уменьшает до 2400 точек и сохраняет без метаданных. Возвращает имя файла.
    static func save(_ data: Data) -> String? {
        guard let image = shrink(data, to: 2400), let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do { try jpeg.write(to: dir.appending(path: name), options: .atomic); return name } catch { return nil }
    }

    static func shrink(_ data: Data, to size: Int) -> UIImage? {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return shrink(s, to: size)
    }
    private static func shrink(_ s: CGImageSource, to size: Int) -> UIImage? {
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: size]
        return CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
    }

    static func image(_ name: String, size: Int) async -> UIImage? {
        await image(at: dir.appending(path: name), size: size)
    }

    /// Сразу, без ожидания: из памяти, а если нет, с диска. Только для одной большой картинки на экране.
    static func ready(at url: URL, size: Int) -> UIImage? {
        let key = "\(url.lastPathComponent)-\(size)" as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let i = shrink(s, to: size) else { return nil }
        cache.setObject(i, forKey: key)
        return i
    }

    static func image(at url: URL, size: Int) async -> UIImage? {
        let key = "\(url.lastPathComponent)-\(size)" as NSString
        if let i = cache.object(forKey: key) { return i }
        let i = await Heavy.decode { CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { shrink($0, to: size) } }
        if let i { cache.setObject(i, forKey: key) }
        return i
    }

    /// Когда и где снято, по метаданным исходного файла.
    static func info(_ data: Data, file: String) -> PhotoInfo {
        var r = PhotoInfo(file: file)
        guard let s = CGImageSourceCreateWithData(data as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return r }
        if let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any], let d = exif[kCGImagePropertyExifDateTimeOriginal] as? String, d.count >= 16 {
            let x = d.split(whereSeparator: { ": ".contains($0) }).compactMap { Int($0) }
            if x.count >= 5 { r.date = String(format: "%04d-%02d-%02d", x[0], x[1], x[2]); r.minute = x[3] * 60 + x[4] }
        }
        if let g = p[kCGImagePropertyGPSDictionary] as? [CFString: Any], let la = g[kCGImagePropertyGPSLatitude] as? Double, let lo = g[kCGImagePropertyGPSLongitude] as? Double {
            r.coord = Coord(lat: g[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -la : la, lon: g[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -lo : lo)
        }
        return r
    }

    /// Убирает файлы удалённых записей. Вызывается при запуске, когда отменить удаление уже нельзя.
    static func clean(keeping names: Set<String>) {
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !names.contains(f) {
            try? FileManager.default.removeItem(at: dir.appending(path: f))
        }
    }
}

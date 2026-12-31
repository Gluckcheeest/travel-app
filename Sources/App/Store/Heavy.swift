import Foundation

/// Распознавание и распаковка картинок на своих потоках.
/// Vision ждёт внутри себя системные очереди. На общих потоках Swift десяток таких ожиданий останавливает всё: снимки, фото мест и карту.
enum Heavy {
    private static let desk = DispatchQueue(label: "daleko.vision", qos: .utility)
    private static let eyes: OperationQueue = { let q = OperationQueue(); q.name = "daleko.images"; q.maxConcurrentOperationCount = 3; q.qualityOfService = .userInitiated; return q }()

    /// По одному: распознавание, чтение текста, оценка обложек.
    static func see<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in desk.async { c.resume(returning: autoreleasepool(invoking: work)) } }
    }
    /// До трёх сразу: чтение файлов картинок.
    static func decode<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in eyes.addOperation { c.resume(returning: autoreleasepool(invoking: work)) } }
    }
}

import Foundation

/// Ссылки и тексты, присланные через «Поделиться», ждут здесь, пока не откроют приложение.
enum Inbox {
    private static var file: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Glance.group)?.appending(path: "inbox.txt") }
    static func add(_ s: String) -> Bool {
        guard let file else { return false }
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        return (try? (old + s + "\n").write(to: file, atomically: true, encoding: .utf8)) != nil
    }
    static func take() -> String? {
        guard let file, let s = try? String(contentsOf: file, encoding: .utf8), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        try? FileManager.default.removeItem(at: file)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

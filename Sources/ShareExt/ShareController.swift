import UIKit
import UniformTypeIdentifiers

/// Принимает ссылку или текст, показывает «Сохранено» и закрывается.
@objc(ShareController)
final class ShareController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .title2)
        label.textColor = .black; label.numberOfLines = 0; label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([label.centerYAnchor.constraint(equalTo: view.centerYAnchor), label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32), label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32)])
        Task { @MainActor in
            var found: [String] = []
            for item in extensionContext?.inputItems.compactMap({ $0 as? NSExtensionItem }) ?? [] {
                if let t = item.attributedContentText?.string, !t.isEmpty { found.append(t) }
                for p in item.attachments ?? [] {
                    if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL { found.append(u.absoluteString) } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), let s = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String { found.append(s) }
                }
            }
            var seen = Set<String>()
            let text = found.filter { seen.insert($0).inserted }.joined(separator: "\n")
            label.text = text.isEmpty ? L("Здесь нет ссылки или текста") : Inbox.add(text) ? L("Сохранено.\nОткрой «Поездки», чтобы выбрать места") : L("Не удалось сохранить")
            try? await Task.sleep(for: .seconds(1.4))
            extensionContext?.completeRequest(returningItems: nil)
        }
    }
}

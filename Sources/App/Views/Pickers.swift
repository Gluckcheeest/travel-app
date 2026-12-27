import PDFKit
import PhotosUI
import SwiftUI
import Vision
import VisionKit

/// Системный сканер: сам находит края листа и выравнивает.
struct Scanner: UIViewControllerRepresentable {
    static var available: Bool { VNDocumentCameraViewController.isSupported }
    var done: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController(); c.delegate = context.coordinator; return c
    }
    func updateUIViewController(_ c: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let owner: Scanner
        init(_ o: Scanner) { owner = o }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            owner.done((0..<scan.pageCount).map { scan.imageOfPage(at: $0) }); owner.dismiss()
        }
        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) { owner.dismiss() }
        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) { owner.dismiss() }
    }
}

enum TextReader {
    /// Распознаёт текст на телефоне и склеивает куски одной строки чека.
    static func rows(_ image: UIImage) async -> [String] {
        guard let cg = image.cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let r = VNRecognizeTextRequest()
            r.recognitionLevel = .accurate
            r.usesLanguageCorrection = false
            r.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(cgImage: cg).perform([r])
            var rows: [(y: CGFloat, h: CGFloat, parts: [(CGFloat, String)])] = []
            for o in (r.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
                guard let t = o.topCandidates(1).first?.string else { continue }
                let b = o.boundingBox
                if let l = rows.last, abs(l.y - b.midY) < max(l.h, b.height) * 0.5 { rows[rows.count - 1].parts.append((b.minX, t)) } else { rows.append((b.midY, b.height, [(b.minX, t)])) }
            }
            return rows.map { $0.parts.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: " ") }
        }.value
    }
}

struct ZoomImage: UIViewRepresentable {
    var image: UIImage
    func makeCoordinator() -> C { C() }
    func makeUIView(context: Context) -> UIScrollView {
        let s = UIScrollView(), v = UIImageView(image: image)
        v.contentMode = .scaleAspectFit
        v.frame = s.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        s.addSubview(v)
        s.delegate = context.coordinator
        s.maximumZoomScale = 5
        s.showsVerticalScrollIndicator = false; s.showsHorizontalScrollIndicator = false
        context.coordinator.view = v
        return s
    }
    func updateUIView(_ s: UIScrollView, context: Context) { context.coordinator.view?.image = image }
    final class C: NSObject, UIScrollViewDelegate {
        weak var view: UIImageView?
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }
    }
}

struct PDFPages: UIViewRepresentable {
    var data: Data
    func makeUIView(context: Context) -> PDFView { let v = PDFView(); v.autoScales = true; v.document = PDFDocument(data: data); return v }
    func updateUIView(_ v: PDFView, context: Context) {}
}

struct MediaPicture: View {
    var name: String
    var size = 700
    @State private var image: UIImage?
    var body: some View {
        DS.fill.overlay { if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false).transition(.opacity) } }.clipped().contentShape(.rect)
            .task(id: name) { let i = await Media.image(name, size: size); withAnimation(.easeOut(duration: 0.2)) { image = i } }
            .accessibilityLabel(L("Фото"))
    }
}

/// Поле в общем стиле форм.
struct FormRow<V: View>: View {
    var title: String
    @ViewBuilder var value: V
    var body: some View { HStack { Text(title); Spacer(); value }.frame(minHeight: 44) }
}

struct ScreenshotPicker: View {
    var title = L("Скриншоты")
    var tile = false
    var done: ([UIImage]) -> Void
    @State private var items: [PhotosPickerItem] = []
    var body: some View {
        PhotosPicker(selection: $items, maxSelectionCount: 10, matching: .images) {
            if tile { WayTile(icon: "photo.on.rectangle", hex: 0x9A2C8F, title: title, sub: L("Прочитаю названия с картинки")) } else { Label(title, systemImage: "photo.on.rectangle").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 44).track(.capsule) }
        }
            .buttonStyle(Press())
            .onChange(of: items) {
                let x = items
                guard !x.isEmpty else { return }
                items = []
                Task { @MainActor in
                    var r: [UIImage] = []
                    for i in x { if let d = try? await i.loadTransferable(type: Data.self), let u = Media.shrink(d, to: 2600) { r.append(u) } }
                    done(r)
                }
            }
    }
}

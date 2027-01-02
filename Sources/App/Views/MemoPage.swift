import AVFoundation
import LinkPresentation
import PDFKit
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

enum Attach {
    /// Файл из «Файлов»: копия в папке приложения и картинка первой страницы.
    static func file(_ u: URL) async -> Attachment? {
        await Task.detached(priority: .userInitiated) {
            let open = u.startAccessingSecurityScopedResource()
            defer { if open { u.stopAccessingSecurityScopedResource() } }
            let t = UTType(filenameExtension: u.pathExtension) ?? .data, title = u.deletingPathExtension().lastPathComponent
            if t.conforms(to: .image) { return (try? Data(contentsOf: u)).flatMap(Media.save).map { Attachment(kind: .photo, ref: $0) } }
            guard t.conforms(to: .pdf) || t.conforms(to: .movie) else { return nil }
            let n = UUID().uuidString + "." + u.pathExtension.lowercased()
            do { try FileManager.default.copyItem(at: u, to: Media.dir.appending(path: n)) } catch { return nil }
            var a = Attachment(kind: t.conforms(to: .pdf) ? .pdf : .video, ref: n, title: title)
            a.thumb = await picture(a)
            return a
        }.value
    }
    static func movie(_ name: String) async -> Attachment { var a = Attachment(kind: .video, ref: name); a.thumb = await picture(a); return a }

    /// Адрес сохраняется сразу, а название и картинка страницы приходят потом, если сеть есть.
    @MainActor static func about(_ a: Attachment) async -> Attachment? {
        guard a.kind == .link, let u = URL(string: a.ref) else { return nil }
        let m = LPMetadataProvider(); m.timeout = 12
        guard let r = try? await m.startFetchingMetadata(for: u) else { return nil }
        var x = a; x.title = (r.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = r.imageProvider ?? r.iconProvider, let d = await withCheckedContinuation({ (c: CheckedContinuation<Data?, Never>) in _ = p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { d, _ in c.resume(returning: d) } }) { x.thumb = small(d) }
        return x
    }
    private static func small(_ d: Data) -> String? { Media.shrink(d, to: 700).flatMap { $0.jpegData(compressionQuality: 0.8) }.flatMap(Media.save) }
    private static func picture(_ a: Attachment) async -> String? {
        let u = Media.dir.appending(path: a.ref)
        if a.kind == .pdf { return PDFDocument(url: u)?.page(at: 0)?.thumbnail(of: CGSize(width: 700, height: 900), for: .cropBox).jpegData(compressionQuality: 0.8).flatMap(Media.save) }
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u)); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 900, height: 900)
        guard let i = try? await g.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image else { return nil }
        return UIImage(cgImage: i).jpegData(compressionQuality: 0.8).flatMap(Media.save)
    }
    /// Для просмотра файлу возвращаем его имя: внутри папки он назван номером.
    static func named(_ a: Attachment) -> URL {
        let u = Media.dir.appending(path: a.ref), t = a.title.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined(separator: " ").prefix(80)
        guard !t.isEmpty else { return u }
        let d = URL.temporaryDirectory.appending(path: a.id.uuidString), x = d.appending(path: t + "." + u.pathExtension)
        if FileManager.default.fileExists(atPath: x.path) { return x }
        do { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); try FileManager.default.linkItem(at: u, to: x); return x } catch { return u }
    }
}

/// Плитка вложения.
struct AttachTile: View {
    var item: Attachment
    var body: some View {
        let pic = item.kind == .photo ? item.ref : item.thumb
        ZStack(alignment: .bottomLeading) {
            if let pic { MediaPicture(name: pic) } else { ZStack { DS.fill; Image(systemName: item.icon).font(.title2).foregroundStyle(DS.mut) } }
            if item.kind == .video { Image(systemName: "play.fill").font(.footnote).foregroundStyle(.white).frame(width: 36, height: 36).background(.black.opacity(0.5), in: .circle).frame(maxWidth: .infinity, maxHeight: .infinity) }
            if item.kind == .pdf || item.kind == .link {
                HStack(spacing: 4) { Image(systemName: item.icon).font(.system(size: 9, weight: .bold)); Text(item.label).font(.caption2.weight(.semibold)).lineLimit(1) }
                    .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading).background(.black.opacity(0.62))
            }
        }
        .clipShape(.rect(cornerRadius: 14, style: .continuous)).accessibilityElement(children: .ignore).accessibilityLabel(item.label)
    }
}

/// Сетка вложений и три способа добавить.
struct AttachBox: View {
    @Binding var items: [Attachment]
    /// В дневнике фото живут отдельной сеткой, здесь остаются видео, файлы и ссылки.
    var photos = true
    @Binding var busy: Bool
    /// Внутри карточки заметки: кнопки маленькие, одной строкой.
    var slim = false
    /// Снимки, которые хранит сама страница: их кнопка стоит первой в том же ряду.
    var lead: Binding<[PhotosPickerItem]>?
    @Environment(\.openURL) private var openURL
    @State private var picked: [PhotosPickerItem] = []
    @State private var filing = false
    @State private var linking = false
    @State private var link = ""
    @State private var problem: String?
    @State private var viewing: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !items.isEmpty, slim { strip } else if !items.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(items) { a in
                        Button { open(a) } label: { AttachTile(item: a).aspectRatio(1, contentMode: .fit).contentShape(.rect) }.buttonStyle(Press())
                            .overlay(alignment: .topTrailing) { Button { withAnimation(DS.quick) { items.removeAll { $0.id == a.id } } } label: { Image(systemName: "xmark.circle.fill").font(.body).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6)).frame(width: 44, height: 44) }.accessibilityLabel(L("Убрать \(a.label)")) }
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
            }
            if linking, slim { LinkField(text: $link, slim: true, close: { withAnimation(DS.move) { linking = false; problem = nil } }) { add($0) }.transition(.opacity) } else { HStack(spacing: lead == nil ? 8 : 6) {
                if let lead { PhotosPicker(selection: lead, maxSelectionCount: 30, matching: .images) { way(L("Фото"), "photo") }.buttonStyle(Press()) }
                PhotosPicker(selection: $picked, maxSelectionCount: 20, matching: photos ? .any(of: [.images, .videos]) : .videos) { way(photos ? slim ? L("Фото") : L("Фото, видео") : L("Видео"), photos ? "photo.on.rectangle.angled" : "video.fill") }.buttonStyle(Press())
                Button { filing = true } label: { way(slim ? "PDF" : L("Файл PDF"), "doc.badge.plus") }.buttonStyle(Press())
                Button { withAnimation(DS.move) { link = ""; problem = nil; linking.toggle() } } label: { way(L("Ссылка"), "link") }.buttonStyle(Press())
            } }
            if linking, !slim { LinkField(text: $link) { add($0) }.transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity)) }
            if busy { HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Копирую в приложение")).font(.caption).foregroundStyle(DS.mut) } }
            if let problem { Text(problem).font(.caption).foregroundStyle(DS.bad) }
        }
        .onChange(of: picked) { if !picked.isEmpty { take() } }
        .fileImporter(isPresented: $filing, allowedContentTypes: [.pdf, .image, .movie], allowsMultipleSelection: true) { r in if case .success(let l) = r { files(l) } }
        .quickLookPreview($viewing, in: items.filter { $0.kind != .link }.map(Attach.named))
        .sensoryFeedback(.success, trigger: items.count)
    }
    /// Вложения лентой: снимок квадратом, файл и ссылка строкой с названием. Листать длинную страницу ради них не нужно.
    private var strip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(items) { a in
                    let flat = a.kind == .pdf || a.kind == .link
                    Button { open(a) } label: {
                        if flat {
                            HStack(spacing: 10) {
                                Group { if let t = a.thumb { MediaPicture(name: t) } else { ZStack { DS.knob; Image(systemName: a.icon).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut) } } }.frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 11, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) { Text(a.title.isEmpty ? a.label : a.title).font(.footnote.weight(.semibold)).lineLimit(1); Text(a.kind == .pdf ? "PDF" : URL(string: a.ref)?.host()?.replacingOccurrences(of: "www.", with: "") ?? a.ref).font(.caption2).foregroundStyle(DS.mut).lineLimit(1) }
                                Spacer(minLength: 26)
                            }
                            .foregroundStyle(DS.ink).padding(6).frame(width: items.count == 1 ? nil : 214, height: 56).containerRelativeFrame(.horizontal) { w, _ in items.count == 1 ? w : 214 }.background(DS.fill, in: .rect(cornerRadius: 16, style: .continuous)).contentShape(.rect)
                        } else { AttachTile(item: a).frame(width: 56, height: 56).contentShape(.rect) }
                    }
                    .buttonStyle(Press()).accessibilityLabel(a.label)
                    .overlay(alignment: flat ? .trailing : .topTrailing) { Button { withAnimation(DS.move) { items.removeAll { $0.id == a.id } } } label: { Image(systemName: "xmark.circle.fill").font(.footnote).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.55)).padding(flat ? 12 : 4).contentShape(Rectangle().inset(by: -6)) }.accessibilityLabel(L("Убрать \(a.label)")) }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal).frame(height: 56)
    }
    @ViewBuilder private func way(_ t: String, _ icon: String) -> some View {
        if slim {
            HStack(spacing: lead == nil ? 6 : 4) { Image(systemName: icon).font(lead == nil ? .footnote.weight(.semibold) : .caption.weight(.semibold)); Text(t).font(lead == nil ? .footnote.weight(.semibold) : .caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                .foregroundStyle(DS.ink).padding(.horizontal, lead == nil ? 10 : 6).frame(maxWidth: .infinity, minHeight: 40).track(.capsule).contentShape(.capsule)
        } else { VStack(spacing: 5) { Image(systemName: icon).font(.body.weight(.semibold)).frame(height: 22); Text(t).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
            .foregroundStyle(DS.ink).frame(maxWidth: .infinity, minHeight: 58).background(DS.fill, in: .rect(cornerRadius: 18, style: .continuous)).contentShape(.rect) }
    }
    private func open(_ a: Attachment) { if a.kind == .link { if let u = URL(string: a.ref) { openURL(u) } } else { viewing = Attach.named(a) } }
    private func put(_ a: Attachment) { withAnimation(DS.move) { items.append(a) } }

    private func take() {
        let l = picked; picked = []; busy = true; problem = nil
        Task { @MainActor in
            var bad = 0
            for p in l {
                if p.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                    if let m = try? await p.loadTransferable(type: PickedMovie.self) { put(await Attach.movie(m.name)) } else { bad += 1 }
                } else if let d = try? await p.loadTransferable(type: Data.self), let n = await Task.detached(operation: { Media.save(d) }).value { put(Attachment(kind: .photo, ref: n)) } else { bad += 1 }
            }
            busy = false; if bad > 0 { problem = L("Не открылось: \(bad)") }
        }
    }
    private func files(_ l: [URL]) {
        busy = true; problem = nil
        Task { @MainActor in
            var bad = 0
            for u in l { if let a = await Attach.file(u) { put(a) } else { bad += 1 } }
            busy = false; if bad > 0 { problem = L("Не открылось: \(bad)") }
        }
    }
    private func add(_ s: String) {
        guard let u = Attachment.url(s) else { problem = L("Это не похоже на ссылку"); return }
        problem = nil; withAnimation(DS.move) { linking = false }
        let a = Attachment(kind: .link, ref: u.absoluteString); put(a)
        Task { @MainActor in if let x = await Attach.about(a), let i = items.firstIndex(where: { $0.id == a.id }) { withAnimation(DS.quick) { items[i] = x } } }
    }
}

/// Строка для ссылки: пусто, значит «Вставить», начали писать, значит «Добавить».
struct LinkField: View {
    @Binding var text: String
    /// Одна невысокая строка на месте кнопок.
    var slim = false
    var close: () -> Void = {}
    var done: (String) -> Void
    @FocusState private var typing: Bool
    var body: some View {
        HStack(spacing: 8) {
            if slim {
                Image(systemName: "link").font(.footnote.weight(.semibold)).foregroundStyle(DS.mut)
                input.font(.subheadline)
                if text.isEmpty { PasteKey(tight: true) { done($0) } } else { Button { done(text) } label: { Text(L("Добавить")).font(.footnote.weight(.semibold)).foregroundStyle(DS.onSolid).padding(.horizontal, 13).frame(height: 30).background(DS.solid, in: .capsule).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()) }
                Button(action: close) { Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(DS.mut).frame(width: 30, height: 40).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(L("Закрыть"))
            } else {
                input.field("link")
                if text.isEmpty { PasteKey { done($0) } } else { Button(L("Добавить")) { done(text) }.buttonStyle(Pill(look: .dark)) }
            }
        }
        .padding(.leading, slim ? 13 : 0).padding(.trailing, slim ? 3 : 0).frame(minHeight: slim ? 40 : 46).background { if slim { Capsule().fill(DS.fill) } }
        .onAppear { typing = true }.animation(DS.quick, value: text.isEmpty)
    }
    private var input: some View { TextField("https://", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).submitLabel(.done).focused($typing).onSubmit { if !text.isEmpty { done(text) } } }
}

struct MemoPage: View {
    var id: UUID?
    var day: Int?
    var place: UUID?
    @Environment(Store.self) private var store
    @Leaving private var dismiss
    @State private var draft: Memo?
    @State private var was: Memo?
    @State private var back = false
    @State private var choosing = false
    @State private var busy = false
    @FocusState private var writing: Bool
    private var key: String { "memo-" + (id?.uuidString ?? "new-\(store.trip?.id.uuidString ?? "")-\(day ?? -1)-\(place?.uuidString ?? "")") }
    private var left: Memo? { guard let d = draft, let was else { return nil }; return d == was || id == nil && d.empty ? nil : d }
    private func fresh() -> Memo { store.trip?.memos.first { $0.id == id } ?? Memo(day: day, placeID: place, made: store.today) }

    var body: some View {
        ScrollView {
            if let t = store.trip, let m = draft {
                VStack(alignment: .leading, spacing: 10) {
                    Text(id == nil ? L("Новая заметка") : L("Заметка")).title()
                    if back { DraftNote { Drafts.drop(key); withAnimation(DS.move) { back = false; draft = fresh(); was = draft } } }
                    where_(t, m)
                    // Один лист бумаги: заголовок, текст и вложения вместе.
                    VStack(alignment: .leading, spacing: 10) {
                        TextField(L("Заголовок"), text: bind(\.title)).font(.title3.weight(.bold)).tracking(-0.3).submitLabel(.next).onSubmit { writing = true }
                        TextField(L("Бронь, код двери, что не забыть"), text: bind(\.text), axis: .vertical).lineSpacing(3).focused($writing).lineLimit(3...24)
                        AttachBox(items: bind(\.items), busy: $busy, slim: true).padding(.top, 2)
                    }
                    .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12).card(26)
                    if let id { Button { store.deleteMemo(id); Drafts.finish(key); dismiss() } label: { Text(L("Удалить заметку")).font(.subheadline.weight(.semibold)).foregroundStyle(DS.bad).frame(maxWidth: .infinity, minHeight: 44) } }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(L("Сохранить")) { if let m = draft { store.saveMemo(m); Drafts.finish(key); dismiss() } }.buttonStyle(Pill(look: .dark, wide: true)).disabled(draft?.empty != false || busy).dock()
        }
        .onAppear {
            guard draft == nil, store.trip != nil else { return }
            let m = fresh(); was = m; draft = m
            if let x = Drafts.take(key, as: Memo.self) { draft = x; back = PageFit.shared.returning == nil }
        }
        .keeping(key, left)
        .sheet(isPresented: $choosing) { if let t = store.trip, let m = draft { MemoOwner(trip: t, memo: m) { d, p in draft?.day = d; draft?.placeID = p } } }
    }
    private func bind<T>(_ k: WritableKeyPath<Memo, T>) -> Binding<T> { Binding(get: { (draft ?? Memo())[keyPath: k] }, set: { draft?[keyPath: k] = $0 }) }

    /// К чему относится: вся поездка, день или место.
    private func where_(_ t: Trip, _ m: Memo) -> some View {
        Button { writing = false; choosing = true } label: {
            HStack(spacing: 7) { Image(systemName: m.placeID != nil ? "mappin" : m.day != nil ? "calendar" : "suitcase.rolling.fill"); Text(t.owner(m)).lineLimit(1); Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).foregroundStyle(DS.mut) }
                .font(.footnote.weight(.semibold)).foregroundStyle(DS.ink).padding(.horizontal, 13).frame(height: 36).track(.capsule).contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(Press()).accessibilityLabel(L("К чему заметка: \(t.owner(m))"))
    }
}

/// К чему относится заметка: дни и места видны сразу, без меню внутри меню.
private struct MemoOwner: View {
    var trip: Trip
    var memo: Memo
    var pick: (Int?, UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        LowSheet {
            VStack(alignment: .leading, spacing: 11) {
                Text(L("К чему заметка?")).title()
                Button { go(nil, nil) } label: { Row(icon: "suitcase.rolling.fill", title: L("Вся поездка"), hex: 0xC76A00) { mark(memo.day == nil && memo.placeID == nil) }.padding(.horizontal, 13).padding(.vertical, 4).card(20).contentShape(.rect) }.buttonStyle(Press())
                Head(L("День"))
                Wrap(gap: 7, line: 7) { ForEach(trip.days.indices, id: \.self) { d in Chip(title: trip.undated ? L("День \(d + 1)") : RuDate.short(trip.date(ofDay: d), trip.timeZone), dot: DS.day(d), on: memo.day == d) { go(d, nil) } } }
                if !trip.places.isEmpty {
                    Head(L("Место"))
                    LazyVStack(spacing: 0) {
                        ForEach(trip.places) { p in
                            Button { go(nil, p.id) } label: { PlaceLine(place: p, sub: p.kind.title, size: 44) { mark(memo.placeID == p.id) }.contentShape(.rect) }.buttonStyle(Press())
                            if p.id != trip.places.last?.id { Divider().padding(.leading, 56) }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 3).card()
                }
            }
        }
    }
    private func mark(_ on: Bool) -> some View { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? DS.ink : DS.mut.opacity(0.5)) }
    private func go(_ d: Int?, _ p: UUID?) { withAnimation(DS.quick) { pick(d, p) }; dismiss() }
}

extension Trip {
    func dayName(_ d: Int) -> String { undated ? L("День \(d + 1)") : L("День \(d + 1), \(RuDate.short(date(ofDay: d), timeZone))") }
    func owner(_ m: Memo) -> String { m.placeID.flatMap(place)?.name ?? m.day.map(dayName) ?? L("Вся поездка") }
}

/// Заметки одним блоком: у дня, места или всей поездки.
struct MemoList: View {
    var trip: Trip
    var memos: [Memo]
    var day: Int?
    var place: UUID?
    /// В обзоре видно, к чему относится каждая.
    var owners = false
    @Environment(UIState.self) private var ui
    var body: some View {
        if memos.isEmpty {
            Button { new() } label: { Row(icon: "note.text.badge.plus", title: L("Добавить заметку"), sub: L("Текст, фото, видео, PDF и ссылки"), hex: 0xC76A00) { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 5).card(20) }.buttonStyle(Press())
        } else {
            VStack(alignment: .leading, spacing: 9) {
                Head(L("Заметки"), link: L("Добавить")) { new() }
                ForEach(memos) { m in Button { ui.page = .memo(m.id, day: nil, place: nil) } label: { MemoCard(memo: m, owner: owners && (m.day != nil || m.placeID != nil) ? trip.owner(m) : nil) }.buttonStyle(Press()) }
            }
        }
    }
    private func new() { ui.page = .memo(nil, day: day, place: place) }
}
struct MemoCard: View {
    var memo: Memo
    var owner: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let owner { Text(owner).font(.caption.weight(.semibold)).foregroundStyle(DS.mut).lineLimit(1) }
            if !memo.title.isEmpty { Text(memo.title).font(.subheadline.weight(.semibold)) }
            if !memo.text.isEmpty { Text(memo.text).font(.subheadline).lineLimit(4) }
            if !memo.items.isEmpty {
                HStack(spacing: 6) {
                    ForEach(memo.items.prefix(4)) { a in AttachTile(item: a).frame(maxWidth: 110).frame(height: 72) }
                    if memo.items.count > 4 { Text("+\(memo.items.count - 4)").font(.subheadline.weight(.semibold)).foregroundStyle(DS.mut).padding(.horizontal, 4) }
                }
            }
        }
        .multilineTextAlignment(.leading).foregroundStyle(DS.ink).padding(13).frame(maxWidth: .infinity, alignment: .leading).card(22).contentShape(.rect)
    }
}

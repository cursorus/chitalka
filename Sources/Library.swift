import UIKit
import PDFKit

struct Book: Codable, Equatable {
    var id: String
    var title: String
    var inTrash: Bool = false
    var lastPage: Int = 0
    var fileName: String { id + ".pdf" }
}

enum BookSize: Int, CaseIterable {
    case small, medium, large

    private static let key = "bookSize"

    static var current: BookSize {
        get { BookSize(rawValue: UserDefaults.standard.object(forKey: key) as? Int ?? 1) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    var title: String {
        switch self {
        case .small: return "Маленькие"
        case .medium: return "Средние"
        case .large: return "Большие"
        }
    }

    var minWidth: CGFloat {
        switch self {
        case .small: return 130
        case .medium: return 180
        case .large: return 250
        }
    }
}

final class Library {
    static let shared = Library()
    static let didChange = Notification.Name("LibraryDidChange")

    private(set) var books: [Book] = []
    private let dir: URL
    private var indexURL: URL { dir.appendingPathComponent("index.json") }
    private let thumbCache = NSCache<NSString, UIImage>()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("Books", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL),
           let saved = try? JSONDecoder().decode([Book].self, from: data) {
            books = saved
        }
    }

    func url(for book: Book) -> URL { dir.appendingPathComponent(book.fileName) }

    func list(trash: Bool) -> [Book] { books.filter { $0.inTrash == trash } }

    private func save(notify: Bool = true) {
        if let data = try? JSONEncoder().encode(books) {
            try? data.write(to: indexURL, options: .atomic)
        }
        if notify { NotificationCenter.default.post(name: Library.didChange, object: nil) }
    }

    func add(from src: URL) {
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        let id = UUID().uuidString
        let dst = dir.appendingPathComponent(id + ".pdf")
        do { try FileManager.default.copyItem(at: src, to: dst) } catch { return }
        books.append(Book(id: id, title: src.deletingPathExtension().lastPathComponent))
        save()
    }

    func setTrash(_ book: Book, _ value: Bool) {
        guard let i = books.firstIndex(where: { $0.id == book.id }) else { return }
        books[i].inTrash = value
        save()
    }

    func deleteForever(_ book: Book) {
        try? FileManager.default.removeItem(at: url(for: book))
        books.removeAll { $0.id == book.id }
        thumbCache.removeObject(forKey: book.id as NSString)
        save()
    }

    func emptyTrash() {
        for b in list(trash: true) {
            try? FileManager.default.removeItem(at: url(for: b))
            thumbCache.removeObject(forKey: b.id as NSString)
        }
        books.removeAll { $0.inTrash }
        save()
    }

    func setPage(_ id: String, _ page: Int) {
        guard let i = books.firstIndex(where: { $0.id == id }) else { return }
        books[i].lastPage = page
        save(notify: false)
    }

    func dropThumbnail(_ id: String) {
        thumbCache.removeObject(forKey: id as NSString)
    }

    func thumbnail(for book: Book, completion: @escaping (UIImage?) -> Void) {
        if let img = thumbCache.object(forKey: book.id as NSString) {
            completion(img)
            return
        }
        let fileURL = url(for: book)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var img: UIImage?
            if let doc = PDFDocument(url: fileURL), let page = doc.page(at: 0) {
                img = page.thumbnail(of: CGSize(width: 420, height: 600), for: .mediaBox)
            }
            if let img = img { self?.thumbCache.setObject(img, forKey: book.id as NSString) }
            DispatchQueue.main.async { completion(img) }
        }
    }
}

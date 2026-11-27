import UIKit
import PDFKit
import QuickLook

/// У QuickLook в качестве названия показывается previewItemTitle
final class BookItem: NSObject, QLPreviewItem {
    let url: URL
    let title: String

    init(url: URL, title: String) {
        self.url = url
        self.title = title
    }

    var previewItemURL: URL? { url }
    var previewItemTitle: String? { title }
}

/// Открывает книгу в системном просмотрщике (как в «Файлах»): страницы слева, разметка и т.д.
final class BookViewer: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
    private static var current: BookViewer?

    private let book: Book
    private let item: BookItem
    private let onClose: () -> Void
    private weak var ql: QLPreviewController?
    private var timer: Timer?
    private var restored = false

    private init(book: Book, onClose: @escaping () -> Void) {
        self.book = book
        self.item = BookItem(url: Library.shared.url(for: book), title: book.title)
        self.onClose = onClose
    }

    static func present(book: Book, from presenter: UIViewController, onClose: @escaping () -> Void) {
        let viewer = BookViewer(book: book, onClose: onClose)
        current = viewer
        let ql = QLPreviewController()
        ql.dataSource = viewer
        ql.delegate = viewer
        ql.modalPresentationStyle = .fullScreen
        viewer.ql = ql
        presenter.present(ql, animated: true) { viewer.startTracking() }
    }

    // MARK: Запоминание страницы (best effort: ищем PDFView внутри QuickLook)

    private func startTracking() {
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard let root = ql?.view, let pdf = findPDFView(in: root), let doc = pdf.document else { return }
        if !restored {
            restored = true
            let saved = Library.shared.lastPage(of: book.id)
            if saved > 0, let page = doc.page(at: saved) { pdf.go(to: page) }
            return
        }
        if let page = pdf.currentPage {
            Library.shared.setPage(book.id, doc.index(for: page))
        }
    }

    private func findPDFView(in view: UIView) -> PDFView? {
        if let p = view as? PDFView { return p }
        for sub in view.subviews {
            if let p = findPDFView(in: sub) { return p }
        }
        return nil
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        Library.shared.dropThumbnail(book.id)
        onClose()
        if BookViewer.current === self { BookViewer.current = nil }
    }

    // MARK: QLPreviewController

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        item
    }

    func previewController(_ controller: QLPreviewController,
                           editingModeFor previewItem: QLPreviewItem) -> QLPreviewItemEditingMode {
        .updateContents
    }

    func previewController(_ controller: QLPreviewController, didUpdateContentsOf previewItem: QLPreviewItem) {
        Library.shared.dropThumbnail(book.id)
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        finish()
    }
}

import UIKit
import PDFKit

final class ReaderViewController: UIViewController {
    private let book: Book
    private let pdfView = PDFView()
    private var restored = false

    init(book: Book) {
        self.book = book
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = book.title
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = .systemBackground

        pdfView.frame = view.bounds
        pdfView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = .systemGray5
        pdfView.document = PDFDocument(url: Library.shared.url(for: book))
        view.addSubview(pdfView)

        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged),
                                               name: .PDFViewPageChanged, object: pdfView)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !restored, view.bounds.width > 0 else { return }
        if book.lastPage > 0, let page = pdfView.document?.page(at: book.lastPage) {
            pdfView.go(to: page)
        }
        restored = true
    }

    @objc private func pageChanged() {
        guard restored, let doc = pdfView.document, let page = pdfView.currentPage else { return }
        Library.shared.setPage(book.id, doc.index(for: page))
    }
}

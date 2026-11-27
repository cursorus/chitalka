import UIKit
import PDFKit
import QuickLook

final class ReaderViewController: UIViewController, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
    private let book: Book
    private let pdfView = PDFView()
    private let thumbs = PDFThumbnailView()
    private var thumbsWidth: NSLayoutConstraint!
    private var restored = false

    private let sidebarKey = "sidebarOn"
    private let sidebarWidth: CGFloat = 130
    private var sidebarOn: Bool {
        get { UserDefaults.standard.bool(forKey: sidebarKey) }
        set { UserDefaults.standard.set(newValue, forKey: sidebarKey) }
    }

    private var fileURL: URL { Library.shared.url(for: book) }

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
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"),
                                                            menu: makeMenu())

        pdfView.translatesAutoresizingMaskIntoConstraints = false
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = .systemGray5
        pdfView.document = PDFDocument(url: fileURL)

        thumbs.translatesAutoresizingMaskIntoConstraints = false
        thumbs.pdfView = pdfView
        thumbs.thumbnailSize = CGSize(width: 90, height: 125)
        thumbs.layoutMode = .vertical
        thumbs.backgroundColor = .secondarySystemBackground
        thumbs.clipsToBounds = true

        view.addSubview(thumbs)
        view.addSubview(pdfView)

        thumbsWidth = thumbs.widthAnchor.constraint(equalToConstant: sidebarOn ? sidebarWidth : 0)
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            thumbs.topAnchor.constraint(equalTo: g.topAnchor),
            thumbs.bottomAnchor.constraint(equalTo: g.bottomAnchor),
            thumbs.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            thumbsWidth,
            pdfView.topAnchor.constraint(equalTo: g.topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: g.bottomAnchor),
            pdfView.leadingAnchor.constraint(equalTo: thumbs.trailingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: g.trailingAnchor)
        ])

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

    // MARK: Menu

    private func makeMenu() -> UIMenu {
        let pages = UIAction(title: "Страницы слева", image: UIImage(systemName: "sidebar.left"),
                             state: sidebarOn ? .on : .off) { [weak self] _ in
            self?.toggleSidebar()
        }
        let draw = UIAction(title: "Рисовать", image: UIImage(systemName: "pencil.tip.crop.circle")) { [weak self] _ in
            self?.startMarkup()
        }
        return UIMenu(children: [pages, draw])
    }

    private func toggleSidebar() {
        sidebarOn.toggle()
        thumbsWidth.constant = sidebarOn ? sidebarWidth : 0
        UIView.animate(withDuration: 0.25) { self.view.layoutIfNeeded() }
        navigationItem.rightBarButtonItem?.menu = makeMenu()
    }

    // MARK: Markup (системный QuickLook, как в Файлах)

    private func startMarkup() {
        let ql = QLPreviewController()
        ql.dataSource = self
        ql.delegate = self
        ql.modalPresentationStyle = .fullScreen
        present(ql, animated: true)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        fileURL as NSURL
    }

    func previewController(_ controller: QLPreviewController,
                           editingModeFor previewItem: QLPreviewItem) -> QLPreviewItemEditingMode {
        .updateContents
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        reloadDocument()
    }

    private func reloadDocument() {
        var idx = book.lastPage
        if let doc = pdfView.document, let page = pdfView.currentPage { idx = doc.index(for: page) }
        Library.shared.dropThumbnail(book.id)
        pdfView.document = PDFDocument(url: fileURL)
        thumbs.pdfView = pdfView
        if let page = pdfView.document?.page(at: idx) { pdfView.go(to: page) }
    }
}

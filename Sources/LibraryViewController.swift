import UIKit
import UniformTypeIdentifiers

final class BookCell: UICollectionViewCell {
    static let reuseID = "BookCell"
    let cover = UIImageView()
    var bookID = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        cover.contentMode = .scaleAspectFill
        cover.clipsToBounds = true
        cover.backgroundColor = .secondarySystemBackground
        cover.layer.cornerRadius = 8
        cover.layer.borderWidth = 0.5
        cover.layer.borderColor = UIColor.separator.cgColor
        cover.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(cover)
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: contentView.topAnchor),
            cover.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        cover.layer.borderColor = UIColor.separator.cgColor
    }
}

final class LibraryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, UIDocumentPickerDelegate {
    private let trash: Bool
    private var books: [Book] = []
    private var collectionView: UICollectionView!
    private let emptyLabel = UILabel()

    init(trash: Bool) {
        self.trash = trash
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = trash ? "Корзина" : "Книги"
        navigationItem.largeTitleDisplayMode = .never

        if trash {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Очистить", style: .plain,
                                                                target: self, action: #selector(emptyTrashTapped))
        } else {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add,
                                                               target: self, action: #selector(addTapped))
            navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"),
                                                                menu: makeMenu())
        }

        let layout = UICollectionViewCompositionalLayout { _, env in
            let width = env.container.effectiveContentSize.width
            let inset: CGFloat = 24
            let spacing: CGFloat = 24
            let minW = BookSize.current.minWidth
            let cols = max(2, Int((width - inset * 2 + spacing) / (minW + spacing)))
            let itemW = (width - inset * 2 - spacing * CGFloat(cols - 1)) / CGFloat(cols)
            let itemH = itemW * 1.4
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1),
                                                                heightDimension: .fractionalHeight(1)))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(itemH)),
                subitem: item, count: cols)
            group.interItemSpacing = .fixed(spacing)
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = spacing
            section.contentInsets = NSDirectionalEdgeInsets(top: 24, leading: inset, bottom: 24, trailing: inset)
            return section
        }

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .systemBackground
        collectionView.register(BookCell.self, forCellWithReuseIdentifier: BookCell.reuseID)
        collectionView.dataSource = self
        collectionView.delegate = self
        view.addSubview(collectionView)

        emptyLabel.text = trash ? "Корзина пуста" : "Нет книг\nНажми «+», чтобы добавить PDF"
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.font = .preferredFont(forTextStyle: .body)
        collectionView.backgroundView = emptyLabel

        NotificationCenter.default.addObserver(self, selector: #selector(reload),
                                               name: Library.didChange, object: nil)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        collectionView.collectionViewLayout.invalidateLayout()
        reload()
    }

    private func makeMenu() -> UIMenu {
        let sizes = BookSize.allCases.map { size in
            UIAction(title: size.title, state: BookSize.current == size ? .on : .off) { [weak self] _ in
                BookSize.current = size
                self?.collectionView.collectionViewLayout.invalidateLayout()
                self?.reload()
            }
        }
        let sizeMenu = UIMenu(title: "Размер книг", image: UIImage(systemName: "square.grid.2x2"), children: sizes)
        let hasTrash = !Library.shared.list(trash: true).isEmpty
        let trashAction = UIAction(title: "Корзина",
                                   image: UIImage(systemName: hasTrash ? "trash.fill" : "trash")) { [weak self] _ in
            self?.openTrash()
        }
        return UIMenu(children: [sizeMenu, trashAction])
    }

    @objc private func reload() {
        books = Library.shared.list(trash: trash)
        emptyLabel.isHidden = !books.isEmpty
        if trash {
            navigationItem.rightBarButtonItem?.isEnabled = !books.isEmpty
        } else {
            navigationItem.rightBarButtonItem?.menu = makeMenu()
        }
        collectionView.reloadData()
    }

    // MARK: Actions

    @objc private func addTapped() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        present(picker, animated: true)
    }

    private func openTrash() {
        navigationController?.pushViewController(LibraryViewController(trash: true), animated: true)
    }

    @objc private func emptyTrashTapped() {
        let alert = UIAlertController(title: "Очистить корзину?", message: "Книги будут удалены навсегда.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Очистить", style: .destructive) { _ in
            Library.shared.emptyTrash()
        })
        present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        urls.forEach { Library.shared.add(from: $0) }
    }

    // MARK: Collection view

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        books.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BookCell.reuseID, for: indexPath) as! BookCell
        let book = books[indexPath.item]
        cell.bookID = book.id
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = book.title
        cell.cover.image = nil
        Library.shared.thumbnail(for: book) { [weak cell] img in
            if cell?.bookID == book.id { cell?.cover.image = img }
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard !trash else { return }
        let book = books[indexPath.item]
        navigationController?.pushViewController(ReaderViewController(book: book), animated: true)
    }

    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? {
        let book = books[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [trash] _ in
            if trash {
                let restore = UIAction(title: "Восстановить",
                                       image: UIImage(systemName: "arrow.uturn.backward")) { _ in
                    Library.shared.setTrash(book, false)
                }
                let delete = UIAction(title: "Удалить навсегда",
                                      image: UIImage(systemName: "trash"),
                                      attributes: .destructive) { _ in
                    Library.shared.deleteForever(book)
                }
                return UIMenu(children: [restore, delete])
            } else {
                let toTrash = UIAction(title: "В корзину",
                                       image: UIImage(systemName: "trash"),
                                       attributes: .destructive) { _ in
                    Library.shared.setTrash(book, true)
                }
                return UIMenu(children: [toTrash])
            }
        }
    }
}

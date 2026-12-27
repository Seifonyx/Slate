import UIKit

/// In place of the keys: all emoji in their groups, the recent ones first. It is made when it opens and thrown away when it
/// closes: drawn emoji take a lot of the little memory iOS gives a keyboard.
final class EmojiView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    var pick: (String) -> Void = { _ in }, close: () -> Void = {}, search: () -> Void = {}, delete: () -> Void = {}, press: () -> Void = {}

    private let groups: [(name: String, items: [String])]
    private let palette: Palette
    private let grid: UICollectionView, strip = UIStackView(), find = UIButton(type: .system)
    private let back = UIButton(type: .system), erase = UIButton(type: .system)
    private var tabs = [UIButton]()
    private static let icons = ["Recent": "clock", "Faces": "face.smiling", "Hearts": "heart", "People": "hand.raised", "Animals": "leaf", "Food": "fork.knife",
                                "Activity": "soccerball", "Travel": "car", "Objects": "lightbulb", "Signs": "checkmark.circle", "Flags": "flag"]

    init(book: Emoji, recent: [String], palette: Palette) {
        self.palette = palette
        var all: [(name: String, items: [String])] = book.groups.map { (name: $0.name, items: $0.items.map(\.text)) }
        if !recent.isEmpty { all.insert((name: "Recent", items: recent), at: 0) }
        groups = all
        let flow = UICollectionViewFlowLayout()
        flow.minimumInteritemSpacing = 0; flow.minimumLineSpacing = 2; flow.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 8, right: 6)
        flow.headerReferenceSize = CGSize(width: 0, height: 24)
        grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: .zero)
        accessibilityIdentifier = "emoji"; backgroundColor = palette.ground ?? palette.back
        grid.backgroundColor = .clear; grid.dataSource = self; grid.delegate = self
        grid.register(One.self, forCellWithReuseIdentifier: "one")
        grid.register(Title.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "title")
        find.setTitle("  Search emoji", for: .normal); find.setImage(symbol("magnifyingglass", 14, .medium), for: .normal)
        find.titleLabel?.font = .systemFont(ofSize: 15); find.contentHorizontalAlignment = .leading; find.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        find.backgroundColor = palette.key; find.tintColor = palette.faint; find.layer.cornerRadius = 9; find.layer.cornerCurve = .continuous
        find.accessibilityIdentifier = "emoji-search"; find.addAction(UIAction { [weak self] _ in self?.press(); self?.search() }, for: .touchUpInside)
        back.setTitle("ABC", for: .normal); back.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium); back.tintColor = palette.ink
        back.accessibilityIdentifier = "emoji-back"; back.addAction(UIAction { [weak self] _ in self?.press(); self?.close() }, for: .touchUpInside)
        erase.setImage(symbol("delete.left", 17), for: .normal); erase.tintColor = palette.ink; erase.accessibilityLabel = "Delete"
        erase.addAction(UIAction { [weak self] _ in self?.press(); self?.delete() }, for: .touchDown)
        strip.distribution = .fillEqually
        for (i, g) in groups.enumerated() {
            let b = UIButton(type: .system)
            b.setImage(symbol(Self.icons[g.name] ?? "circle", 15), for: .normal); b.accessibilityLabel = g.name
            b.addAction(UIAction { [weak self] _ in self?.go(i) }, for: .touchUpInside)
            tabs.append(b); strip.addArrangedSubview(b)
        }
        for v in [grid, find, back, erase, strip] { addSubview(v) }
        mark(0)
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        find.frame = CGRect(x: 8, y: 6, width: w - 16, height: 34)
        grid.frame = CGRect(x: 0, y: 44, width: w, height: h - 44 - 42)
        back.frame = CGRect(x: 4, y: h - 42, width: 52, height: 40); erase.frame = CGRect(x: w - 52, y: h - 42, width: 48, height: 40)
        strip.frame = CGRect(x: 56, y: h - 42, width: w - 108, height: 40)
    }

    private func go(_ i: Int) {
        press(); mark(i)
        guard let a = grid.layoutAttributesForSupplementaryElement(ofKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: i)) else { return }
        let end = max(0, grid.contentSize.height - grid.bounds.height)
        grid.setContentOffset(CGPoint(x: 0, y: min(a.frame.minY, end)), animated: false)
    }
    private func mark(_ i: Int) { for (k, b) in tabs.enumerated() { b.tintColor = k == i ? palette.ink : palette.faint.withAlphaComponent(0.7) } }

    func scrollViewDidScroll(_ s: UIScrollView) {
        guard s.isDragging || s.isDecelerating, let first = grid.indexPathsForVisibleItems.min() else { return }
        mark(first.section)
    }

    func numberOfSections(in c: UICollectionView) -> Int { groups.count }
    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { groups[s].items.count }
    func collectionView(_ c: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt at: IndexPath) -> CGSize {
        let n = max(8, floor((c.bounds.width - 12) / 46)); return CGSize(width: floor((c.bounds.width - 12) / n), height: 42)
    }
    func collectionView(_ c: UICollectionView, cellForItemAt at: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: "one", for: at) as! One
        cell.label.text = groups[at.section].items[at.item]
        cell.isAccessibilityElement = true; cell.accessibilityLabel = cell.label.text; cell.accessibilityIdentifier = "emoji-\(at.section)-\(at.item)"
        return cell
    }
    func collectionView(_ c: UICollectionView, viewForSupplementaryElementOfKind k: String, at: IndexPath) -> UICollectionReusableView {
        let t = c.dequeueReusableSupplementaryView(ofKind: k, withReuseIdentifier: "title", for: at) as! Title
        t.label.text = groups[at.section].name; t.label.textColor = palette.faint
        return t
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt at: IndexPath) { press(); pick(groups[at.section].items[at.item]) }

    private final class One: UICollectionViewCell {
        let label = UILabel()
        override init(frame: CGRect) { super.init(frame: frame); label.font = .systemFont(ofSize: 30); label.textAlignment = .center; contentView.addSubview(label) }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() { super.layoutSubviews(); label.frame = bounds }
        override var isHighlighted: Bool { didSet { label.alpha = isHighlighted ? 0.5 : 1 } }
    }
    private final class Title: UICollectionReusableView {
        let label = UILabel()
        override init(frame: CGRect) { super.init(frame: frame); label.font = .systemFont(ofSize: 12, weight: .medium); addSubview(label) }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() { super.layoutSubviews(); label.frame = bounds.insetBy(dx: 14, dy: 0) }
    }
}

/// In place of the bar while searching: what is asked for, and what was found. The keys below type into it.
final class FindView: UIView {
    var pick: (String) -> Void = { _ in }, close: () -> Void = {}
    private let asked = UILabel(), end = UIButton(type: .system), row = UIScrollView(), none = UILabel()
    private var palette = Palette.night

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "find"
        asked.font = .systemFont(ofSize: 16, weight: .medium); asked.lineBreakMode = .byTruncatingHead; asked.accessibilityIdentifier = "find-asked"
        end.setImage(symbol("xmark", 14, .semibold), for: .normal); end.accessibilityLabel = "End search"; end.accessibilityIdentifier = "find-end"
        end.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        row.showsHorizontalScrollIndicator = false
        none.font = .systemFont(ofSize: 14)
        for v in [asked, end, row, none] { addSubview(v) }
    }
    required init?(coder: NSCoder) { nil }

    func show(_ text: String, _ found: [String], _ p: Palette) {
        palette = p; backgroundColor = p.ground ?? p.back; end.tintColor = p.ink
        asked.text = text.isEmpty ? "Search" : text; asked.textColor = text.isEmpty ? p.faint : p.ink
        none.text = found.isEmpty ? (text.isEmpty ? "love, pizza, mabrook" : "Nothing found") : ""; none.textColor = p.faint
        row.subviews.forEach { $0.removeFromSuperview() }
        for (i, e) in found.prefix(40).enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(e, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 28); b.frame = CGRect(x: i * 42, y: 0, width: 42, height: 46)
            b.accessibilityIdentifier = "found-\(i)"; b.addAction(UIAction { [weak self] _ in self?.pick(e) }, for: .touchUpInside)
            row.addSubview(b)
        }
        row.contentSize = CGSize(width: min(found.count, 40) * 42, height: 40); row.contentOffset = .zero
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        end.frame = CGRect(x: 2, y: 0, width: 42, height: h); asked.frame = CGRect(x: 46, y: 0, width: 92, height: h)
        row.frame = CGRect(x: 144, y: 0, width: bounds.width - 146, height: h); none.frame = row.frame
    }
}

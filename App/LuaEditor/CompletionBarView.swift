import LuaCompletion
import UIKit

/// The row above the keyboard keys: a line describing the best completion
/// or the selected argument, and the completions as buttons. Tapping one
/// inserts it; holding one shows its documentation.
final class CompletionBarView: UIView {
    static let height: CGFloat = 52

    var onSelect: ((CompletionItem) -> Void)?
    var onShowDocumentation: ((CompletionItem) -> Void)?

    private let caption = UILabel()
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var items: [CompletionItem] = []
    private let maximumButtons = 30

    override init(frame: CGRect) {
        super.init(frame: frame)
        caption.font = .systemFont(ofSize: 12)
        caption.textColor = .secondaryLabel
        caption.lineBreakMode = .byTruncatingTail
        caption.accessibilityIdentifier = "completionCaption"
        caption.translatesAutoresizingMaskIntoConstraints = false

        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        addSubview(caption)
        addSubview(scrollView)

        let guide = safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            caption.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 10),
            caption.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -10),
            caption.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            caption.heightAnchor.constraint(equalToConstant: 15),

            scrollView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: caption.bottomAnchor, constant: 2),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -4),
            stack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor, constant: -4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `items`, the first one highlighted as the one Tab accepts
    /// when `highlightFirst` is set.
    func show(_ items: [CompletionItem], caption text: String?, highlightFirst: Bool) {
        let shown = Array(items.prefix(maximumButtons))
        caption.text = text
        guard shown != self.items || stack.arrangedSubviews.isEmpty != shown.isEmpty else {
            highlight(first: highlightFirst)
            return
        }
        self.items = shown
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, item) in shown.enumerated() {
            stack.addArrangedSubview(button(for: item, index: index))
        }
        highlight(first: highlightFirst)
        scrollView.setContentOffset(.zero, animated: false)
    }

    private func highlight(first: Bool) {
        for (index, view) in stack.arrangedSubviews.enumerated() {
            guard let button = view as? UIButton, var configuration = button.configuration else { continue }
            configuration.baseBackgroundColor = index == 0 && first ? UIColor.tintColor.withAlphaComponent(0.22) : Self.chipColor
            button.configuration = configuration
        }
    }

    private static let chipColor = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 0.32, alpha: 1) : .white
    }

    private func button(for item: CompletionItem, index: Int) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = Self.chipColor
        configuration.baseForegroundColor = .label
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 10)

        var glyph = AttributeContainer()
        glyph.font = UIFont.systemFont(ofSize: 12, weight: .bold)
        glyph.foregroundColor = Self.color(for: item.kind)
        var text = AttributeContainer()
        text.font = UIFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        var title = AttributedString(Self.symbol(for: item.kind) + " ", attributes: glyph)
        title.append(AttributedString(item.label, attributes: text))
        configuration.attributedTitle = title

        let button = UIButton(configuration: configuration)
        button.tag = index
        button.accessibilityLabel = item.label
        button.accessibilityHint = item.summary
        button.accessibilityIdentifier = "completion.\(item.label)"
        button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
        button.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        return button
    }

    @objc private func tapped(_ sender: UIButton) {
        guard items.indices.contains(sender.tag) else { return }
        UIDevice.current.playInputClick()
        onSelect?(items[sender.tag])
    }

    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let tag = recognizer.view?.tag, items.indices.contains(tag) else { return }
        onShowDocumentation?(items[tag])
    }

    static func symbol(for kind: CompletionItem.Kind) -> String {
        switch kind {
        case .keyword: return "K"
        case .template: return "T"
        case .function: return "ƒ"
        case .method: return "M"
        case .value: return "V"
        case .library: return "L"
        case .variable: return "x"
        case .parameter: return "p"
        case .field: return "F"
        case .module: return "R"
        case .suggestion: return "•"
        }
    }

    static func color(for kind: CompletionItem.Kind) -> UIColor {
        switch kind {
        case .keyword: return .systemPink
        case .template: return .systemPurple
        case .function, .method: return .systemBlue
        case .value, .field: return .systemTeal
        case .library, .module: return .systemOrange
        case .variable, .parameter: return .systemGreen
        case .suggestion: return .systemIndigo
        }
    }
}

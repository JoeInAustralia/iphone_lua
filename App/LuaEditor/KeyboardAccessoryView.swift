import Runestone
import UIKit

/// A bar above the on-screen keyboard: a row of completions, and below it
/// keys for programming: placeholder navigation, the function catalogue,
/// indent, cursor movement, common punctuation, undo and redo.
final class KeyboardAccessoryView: UIInputView, UIInputViewAudioFeedback {
    private enum Key {
        case insert(String)
        case indent, outdent
        case move(UITextLayoutDirection)
        case undo, redo, dismiss
        case previousPlaceholder, nextPlaceholder, catalogue
    }

    /// Keys that the editor handles.
    enum Action {
        case previousPlaceholder, nextPlaceholder, catalogue
    }

    static let keyRowHeight: CGFloat = 48

    let completionBar = CompletionBarView()
    /// Called for the placeholder and catalogue keys.
    var onAction: ((Action) -> Void)?
    private let keyRow = UIView()
    private var previousButton: UIButton?
    private var nextButton: UIButton?

    private weak var textView: TextView?
    private var prompt: ConsolePrompt? { (textView as? LuaTextView)?.prompt }
    private var keys: [Key] = []
    /// Holds the scrolling keys; its right edge fades out to show that more
    /// keys are off screen.
    private let scrollContainer = UIView()
    private let fade = CAGradientLayer()

    var enableInputClicksWhenVisible: Bool { true }

    init(textView: TextView) {
        self.textView = textView
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: Self.keyRowHeight + CompletionBarView.height),
                   inputViewStyle: .keyboard)
        autoresizingMask = .flexibleWidth
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.keyRowHeight + CompletionBarView.height)
    }

    /// Enables the placeholder keys to match the editor's state.
    func setPlaceholderNavigation(previous: Bool, next: Bool) {
        previousButton?.isEnabled = previous
        nextButton?.isEnabled = next
    }

    private func build() {
        let previous = button(.previousPlaceholder, symbol: "arrow.left.to.line", label: "Previous placeholder")
        let next = button(.nextPlaceholder, symbol: "arrow.right.to.line", label: "Next placeholder")
        previous.accessibilityIdentifier = "previousPlaceholder"
        next.accessibilityIdentifier = "nextPlaceholder"
        previous.isEnabled = false
        next.isEnabled = false
        previousButton = previous
        nextButton = next
        let catalogue = button(.catalogue, symbol: "book", label: "Function catalogue")
        catalogue.accessibilityIdentifier = "catalogueKey"
        let scrolling: [UIView] = [
            previous,
            next,
            catalogue,
            button(.outdent, symbol: "decrease.indent", label: "Outdent"),
            button(.indent, symbol: "increase.indent", label: "Indent"),
            button(.move(.left), symbol: "arrow.left", label: "Left"),
            button(.move(.up), symbol: "arrow.up", label: "Up"),
            button(.move(.down), symbol: "arrow.down", label: "Down"),
            button(.move(.right), symbol: "arrow.right", label: "Right"),
        ] + ["(", ")", "{", "}", "[", "]", "=", "\"", "'", ",", ".", ":", "#",
             "+", "-", "*", "/", "<", ">", "~", "_", "%", "^", ";"].map {
            button(.insert($0), title: $0)
        }
        let fixed: [UIView] = [
            button(.undo, symbol: "arrow.uturn.backward", label: "Undo"),
            button(.redo, symbol: "arrow.uturn.forward", label: "Redo"),
            button(.dismiss, symbol: "keyboard.chevron.compact.down", label: "Hide keyboard"),
        ]

        let scrollStack = UIStackView(arrangedSubviews: scrolling)
        scrollStack.spacing = 6
        scrollStack.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(scrollStack)

        let fixedStack = UIStackView(arrangedSubviews: fixed)
        fixedStack.spacing = 6
        fixedStack.translatesAutoresizingMaskIntoConstraints = false

        scrollContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollContainer.addSubview(scrollView)
        fade.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        scrollContainer.layer.mask = fade
        keyRow.translatesAutoresizingMaskIntoConstraints = false
        completionBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(completionBar)
        addSubview(keyRow)
        keyRow.addSubview(scrollContainer)
        keyRow.addSubview(fixedStack)

        let guide = safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            completionBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            completionBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            completionBar.topAnchor.constraint(equalTo: topAnchor),
            completionBar.heightAnchor.constraint(equalToConstant: CompletionBarView.height),
            keyRow.leadingAnchor.constraint(equalTo: leadingAnchor),
            keyRow.trailingAnchor.constraint(equalTo: trailingAnchor),
            keyRow.topAnchor.constraint(equalTo: completionBar.bottomAnchor),
            keyRow.bottomAnchor.constraint(equalTo: bottomAnchor),

            scrollContainer.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            scrollContainer.topAnchor.constraint(equalTo: keyRow.topAnchor),
            scrollContainer.bottomAnchor.constraint(equalTo: keyRow.bottomAnchor),
            scrollContainer.trailingAnchor.constraint(equalTo: fixedStack.leadingAnchor, constant: -4),
            scrollView.leadingAnchor.constraint(equalTo: scrollContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: scrollContainer.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: scrollContainer.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: scrollContainer.bottomAnchor),

            scrollStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 6),
            scrollStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -6),
            scrollStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 6),
            scrollStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -6),
            scrollStack.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor, constant: -12),

            fixedStack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -6),
            fixedStack.topAnchor.constraint(equalTo: keyRow.topAnchor, constant: 6),
            fixedStack.bottomAnchor.constraint(equalTo: keyRow.bottomAnchor, constant: -6),
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = scrollContainer.bounds
        let width = max(scrollContainer.bounds.width, 1)
        fade.locations = [0, NSNumber(value: Double(1 - 28 / width)), 1]
        CATransaction.commit()
    }

    private func button(_ key: Key, title: String? = nil, symbol: String? = nil, label: String? = nil) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white
        }
        configuration.baseForegroundColor = .label
        configuration.cornerStyle = .medium
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        if let title {
            var attributes = AttributeContainer()
            attributes.font = UIFont.monospacedSystemFont(ofSize: 18, weight: .regular)
            configuration.attributedTitle = AttributedString(title, attributes: attributes)
        }
        if let symbol {
            configuration.image = UIImage(systemName: symbol)
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        }
        let button = UIButton(configuration: configuration)
        button.tag = keys.count
        keys.append(key)
        button.accessibilityLabel = label ?? title
        button.addTarget(self, action: #selector(keyPressed(_:)), for: .touchUpInside)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
        return button
    }

    @objc private func keyPressed(_ sender: UIButton) {
        guard let textView else { return }
        UIDevice.current.playInputClick()
        switch keys[sender.tag] {
        case .insert(let text):
            textView.insertText(text)
        case .indent:
            textView.shiftRight()
        case .outdent:
            textView.shiftLeft()
        case .move(.up) where prompt?.canRecall(.previous) == true:
            prompt?.recall(.previous)
        case .move(.down) where prompt?.canRecall(.next) == true:
            prompt?.recall(.next)
        case .move(let direction):
            moveCaret(in: textView, direction: direction)
        case .undo:
            if textView.undoManager?.canUndo == true { textView.undoManager?.undo() }
        case .redo:
            if textView.undoManager?.canRedo == true { textView.undoManager?.redo() }
        case .dismiss:
            textView.resignFirstResponder()
        case .previousPlaceholder:
            onAction?(.previousPlaceholder)
        case .nextPlaceholder:
            onAction?(.nextPlaceholder)
        case .catalogue:
            onAction?(.catalogue)
        }
    }

    private func moveCaret(in textView: TextView, direction: UITextLayoutDirection) {
        guard let range = textView.selectedTextRange else { return }
        let backwards = direction == .left || direction == .up
        var position: UITextPosition? = backwards ? range.start : range.end
        // A selection collapses to its edge on the first left or right press.
        if range.isEmpty || direction == .up || direction == .down {
            position = position.flatMap { textView.position(from: $0, in: direction, offset: 1) }
        }
        guard let position, let newRange = textView.textRange(from: position, to: position) else { return }
        textView.selectedTextRange = newRange
        textView.scrollRangeToVisible(textView.selectedRange)
    }
}
